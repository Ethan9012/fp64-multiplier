//---------------------------------------------------------//
//- Digital IC Design 2026                                 //
//-                                                        //
//- Final Project: FP_MUL  (self-checking testbench)       //
//---------------------------------------------------------//

`timescale 1ns/1ps

`include "CHIP.v"

module TEST;

parameter CYCLE = 0.5;      // clock period 0.5 ns -> 2.0 GHz
parameter SIM_CYCLE = 300;

// signals connected to the chip
reg           CLK, RESET;
reg           ENABLE;      
reg    [7:0]  DATA_IN;     
wire   [7:0]  DATA_OUT;    
wire          READY;   

// test data
reg    [63:0] A, B;              
reg    [63:0] Z;                 // actual output (from the chip)
reg    [63:0] C;                 // expected output (golden model)
reg    [31:0] err_count;         
reg    [31:0] sim_count;
integer       i;

reg    [63:0] rand_A, rand_B;    // random test patterns


CHIP CHIP_T(.CLK(CLK), .RESET(RESET), .ENABLE(ENABLE), .DATA_IN(DATA_IN), .DATA_OUT(DATA_OUT), .READY(READY));

always #(CYCLE/2.0) CLK = ~CLK;


//------------------------------------------------------------------
// auto_test: run one test case, A * B
//   1. compute the expected result C (golden model)
//   2. send A, then B, one byte per cycle, lower byte first
//   3. wait for READY
//   4. collect the 8 output bytes into Z, lower byte first
//   5. compare Z with C and print PASS / FAIL
// Inputs are driven and outputs are read at the falling edge, half a
// cycle away from the rising edge where the chip samples (no race).
//------------------------------------------------------------------
task auto_test(input [63:0] val_A, input [63:0] val_B);

    real real_A, real_B, real_Z;
    integer i;

    begin
        A = val_A;
        B = val_B;

        real_A = $bitstoreal(A);        // treat 64 bits as double floating point 
        real_B = $bitstoreal(B);        // treat 64 bits as double floating point 
        real_Z = real_A * real_B;
        C = $realtobits(real_Z);        // treat double floating point as 64 bits
        
        // send value A (8 bits per cycle)
        for(i=0; i<8; i=i+1)
        begin
            @(negedge CLK);             // wait for negedge
            ENABLE = 1'b1;
            DATA_IN = A[(i*8) +: 8];    // the lower byte goes first
        end

        // send value B (8 bits per cycle)
        for(i=0; i<8; i=i+1)
        begin
            @(negedge CLK);
            ENABLE = 1'b1;
            DATA_IN = B[(i*8) +: 8];
        end

        @(negedge CLK);
        ENABLE = 1'b0;

        // wait for READY 
        while(READY !== 1'b1)
            @(negedge CLK);

        // collect 8 output bytes
        for(i=0; i<8; i=i+1)
        begin
            Z[(i*8) +: 8] = DATA_OUT;
            if(i<7)
                @(negedge CLK);
        end

        
        // pass if Z matches C exactly, or both are NaN (sign and fraction ignored)
        if(Z === C || ( Z[62:52] == 11'h7FF && Z[51:0] != 0 && C[62:52] == 11'h7FF && C[51:0] != 0))
        begin
            $display("[PASS]");
            $display("Expected : %b", C);
            $display("Actual   : %b\n", Z);
        end

        else
        begin
            err_count = err_count + 1;
            $display("[FAIL]");
            $display("Expected : %b", C);
            $display("Actual   : %b\n", Z);
        end

    end
endtask



initial
begin
    $fsdbDumpfile("CHIP.fsdb");    // waveform for Verdi
    $fsdbDumpvars;
    CLK=0; RESET=0; ENABLE=0; DATA_IN=0; err_count=0;

    @(negedge CLK) RESET = 1;
    @(negedge CLK) RESET = 0;


    // fixed test patterns
    $display("A = 1.5,  B = 2.0");                   // exact product, no rounding
    auto_test($realtobits(1.5), $realtobits(2.0));
    $display("A = -3.14,  B = 2.5");                 // negative, rounds up (G = 1, S = 1)
    auto_test($realtobits(-3.14), $realtobits(2.5));
    $display("A = 0.3333333333333333,  B = 3.0");    // tie (G = 1, S = 0): round to even, mantissa overflows
    auto_test($realtobits(0.3333333333333333), $realtobits(3.0));


    // random test patterns
    $display("------random test pattern------");
    repeat(20)
    begin
        rand_A = {$random, $random};    // {32 bits, 32 bits}
        rand_B = {$random, $random};

        $display("A = %.17e,  B = %.17e", $bitstoreal(rand_A), $bitstoreal(rand_B));
        auto_test(rand_A, rand_B);
    end


    // special case test patterns
    $display("A = 0.0,  B = 3.0");     // ZERO: 0 * 3.0 = 0
    auto_test(64'h0000000000000000, $realtobits(3.0));
    $display("A = INF,  B = 2.0");     // INF: Inf * 2.0 = Inf
    auto_test(64'h7FF0000000000000, $realtobits(2.0));
    $display("A = NaN,  B = 2.0");     // NaN: NaN * 2.0 = NaN
    auto_test(64'h7FF8000000000000, $realtobits(2.0));
    $display("A = INF,  B = ZERO");    // INF * ZERO = NaN
    auto_test(64'h7FF0000000000000, 64'h0000000000000000);
    $display("A = Max,  B = 2.0");     // Max * 2.0 -> overflow -> INF
    auto_test(64'h7FEFFFFFFFFFFFFF, $realtobits(2.0));
    $display("A = Min,  B = Min");     // Min * Min -> underflow -> ZERO
    auto_test(64'h0010000000000000, 64'h0010000000000000);


    
    $display("=================================================");
    if(err_count != 0)
        $display("Simulation Fail!");
    else
        $display("Simulation OK!!!!");
    $display("=================================================");

    #50 $finish;    
end

endmodule