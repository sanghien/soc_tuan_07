// tb_ahb_lite.sv
// AHB-Lite: pha dia chi / pha du lieu chong lan, burst INCR4, chu ky cho HREADY = 0.
// Interconnect va slave bo nho lay tu Arm Introduction to SoC Design Education Kit,
// Module04 Lab01 lab_files.zip: AHBDCD.v, AHBMUX.v, AHB2BRAM.v (module AHB2MEM).
// Ma cua Arm KHONG nam trong repo: Makefile giai nen zip vao run_*/ (gitignored) luc chay.
// Master AHB-Lite va slave co chu ky cho (S1) viet trong tb nay.
`timescale 1ns/1ps
`default_nettype none

module tb_ahb_lite;
  logic HCLK = 1'b0, HRESETn = 1'b0;
  always #5 HCLK = ~HCLK;
  int unsigned cyc = 0;
  always @(posedge HCLK) cyc <= cyc + 1;

  // Tin hieu bus
  logic [31:0] HADDR, HWDATA, HRDATA;
  logic [1:0]  HTRANS;
  logic        HWRITE;
  logic [2:0]  HSIZE, HBURST;
  logic        HREADY;
  logic        HSEL_S0, HSEL_S1, HSEL_NOMAP;
  logic [3:0]  MUX_SEL;
  logic [31:0] HRDATA_S0, HRDATA_S1;
  logic        HREADYOUT_S0, HREADYOUT_S1;

  localparam logic [1:0] IDLE = 2'b00, BUSY = 2'b01, NONSEQ = 2'b10, SEQ = 2'b11;
  localparam logic [2:0] SINGLE = 3'b000, INCR = 3'b001, INCR4 = 3'b011;

  // ---------------------------------------------------------------------------
  // Interconnect va slave cua Education Kit
  AHBDCD uAHBDCD (
    .HADDR (HADDR),
    .HSEL_S0 (HSEL_S0), .HSEL_S1 (HSEL_S1), .HSEL_S2 (), .HSEL_S3 (), .HSEL_S4 (),
    .HSEL_S5 (), .HSEL_S6 (), .HSEL_S7 (), .HSEL_S8 (), .HSEL_S9 (),
    .HSEL_NOMAP (HSEL_NOMAP), .MUX_SEL (MUX_SEL)
  );
  AHBMUX uAHBMUX (
    .HCLK (HCLK), .HRESETn (HRESETn), .MUX_SEL (MUX_SEL),
    .HRDATA_S0 (HRDATA_S0), .HRDATA_S1 (HRDATA_S1), .HRDATA_S2 (32'h0), .HRDATA_S3 (32'h0),
    .HRDATA_S4 (32'h0), .HRDATA_S5 (32'h0), .HRDATA_S6 (32'h0), .HRDATA_S7 (32'h0),
    .HRDATA_S8 (32'h0), .HRDATA_S9 (32'h0), .HRDATA_NOMAP (32'hDEADDEAD),
    .HREADYOUT_S0 (HREADYOUT_S0), .HREADYOUT_S1 (HREADYOUT_S1), .HREADYOUT_S2 (1'b1),
    .HREADYOUT_S3 (1'b1), .HREADYOUT_S4 (1'b1), .HREADYOUT_S5 (1'b1), .HREADYOUT_S6 (1'b1),
    .HREADYOUT_S7 (1'b1), .HREADYOUT_S8 (1'b1), .HREADYOUT_S9 (1'b1), .HREADYOUT_NOMAP (1'b1),
    .HREADY (HREADY), .HRDATA (HRDATA)
  );
  AHB2MEM #(.MEMWIDTH (12)) uAHB2RAM (
    .HSEL (HSEL_S0), .HCLK (HCLK), .HRESETn (HRESETn), .HREADY (HREADY),
    .HADDR (HADDR), .HTRANS (HTRANS), .HWRITE (HWRITE), .HSIZE (HSIZE),
    .HWDATA (HWDATA), .HREADYOUT (HREADYOUT_S0), .HRDATA (HRDATA_S0)
  );

  // ---------------------------------------------------------------------------
  // Slave S1 (0x5000_0000) trong tb: cfg_wait chu ky HREADYOUT = 0 o dau pha du lieu
  int unsigned cfg_wait = 1;
  logic        s1_dp;          // dang o pha du lieu cua S1
  logic        s1_dp_write;
  logic [31:0] s1_dp_addr;
  int unsigned s1_cnt;
  logic [31:0] s1_mem [logic [31:0]];
  assign HREADYOUT_S1 = !s1_dp || (s1_cnt >= cfg_wait);
  assign HRDATA_S1    = (s1_dp && !s1_dp_write && s1_cnt >= cfg_wait)
                        ? (s1_mem.exists(s1_dp_addr) ? s1_mem[s1_dp_addr] : (s1_dp_addr ^ 32'h0F0F_0F0F)) : 32'h0;
  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      s1_dp <= 1'b0; s1_cnt <= 0; s1_dp_write <= 1'b0; s1_dp_addr <= '0;
    end else begin
      if (s1_dp && !HREADYOUT_S1) s1_cnt <= s1_cnt + 1;
      if (s1_dp && HREADYOUT_S1 && s1_dp_write) s1_mem[s1_dp_addr] = HWDATA;
      if (HREADY) begin
        s1_dp       <= HSEL_S1 && HTRANS[1];
        s1_dp_write <= HWRITE;
        s1_dp_addr  <= HADDR;
        s1_cnt      <= 0;
      end
    end
  end

  // ---------------------------------------------------------------------------
  // Master AHB-Lite: hang doi transfer; pha dia chi cap nhat khi HREADY = 1
  typedef struct { logic [31:0] addr; logic write; logic [31:0] wdata; logic [1:0] trans; logic [2:0] burst; string tag; int beat; } xfer_t;
  xfer_t xq[$];
  xfer_t ap, dp;               // transfer o pha dia chi / pha du lieu
  logic  ap_v = 1'b0, dp_v = 1'b0;
  int unsigned ap_start, dp_start;

  // Ghi nhan ket qua
  typedef struct { string tag; int beat; logic write; logic [31:0] addr; int unsigned a_first, a_last, d_first, d_last; logic [31:0] rdata; } rec_t;
  rec_t recs[$];
  int unsigned a_first_cur;

  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      HADDR <= '0; HTRANS <= IDLE; HWRITE <= 1'b0; HSIZE <= 3'b010; HBURST <= SINGLE; HWDATA <= '0;
      ap_v <= 1'b0; dp_v <= 1'b0;
    end else if (HREADY) begin
      // Ket thuc pha du lieu
      if (dp_v) begin
        rec_t r;
        r.tag = dp.tag; r.beat = dp.beat; r.write = dp.write; r.addr = dp.addr;
        r.a_first = ap_start; r.a_last = dp_start - 1; r.d_first = dp_start; r.d_last = cyc;
        r.rdata = HRDATA;
        recs.push_back(r);
      end
      // Pha dia chi hien tai -> pha du lieu
      dp_v <= ap_v;
      if (ap_v) begin
        dp <= ap; dp_start <= cyc + 1;
        HWDATA <= ap.write ? ap.wdata : 32'h0;
        ap_start <= a_first_cur;
      end
      // Pha dia chi moi
      if (xq.size() > 0) begin
        automatic xfer_t x = xq.pop_front();
        ap <= x; ap_v <= 1'b1; a_first_cur <= cyc + 1;
        HADDR <= x.addr; HTRANS <= x.trans; HWRITE <= x.write; HSIZE <= 3'b010; HBURST <= x.burst;
      end else begin
        ap_v <= 1'b0; HTRANS <= IDLE; HBURST <= SINGLE;
      end
    end
  end

  task automatic push_burst(string tag, logic [31:0] start, int n, logic write, logic [2:0] burst, logic [31:0] wbase);
    for (int k = 0; k < n; k++) begin
      xfer_t x;
      x.addr = start + 4 * k; x.write = write; x.wdata = wbase + k;
      x.trans = (k == 0) ? NONSEQ : SEQ; x.burst = burst; x.tag = tag; x.beat = k;
      xq.push_back(x);
    end
  endtask
  task automatic wait_idle();
    while (xq.size() > 0 || ap_v || dp_v) @(posedge HCLK);
    @(posedge HCLK);
  endtask

  // CSV
  int csv_fd = 0;
  bit csv_on = 1'b0;
  always @(posedge HCLK) if (csv_on && csv_fd != 0)
    $fdisplay(csv_fd, "%0d,%08h,%0d,%0d,%0d,%0d,%08h,%08h,%0d,%0d,%0d,%0d,%0d,%s,%s",
      cyc, HADDR, HTRANS, HWRITE, HSIZE, HBURST, HWDATA, HRDATA, HREADY, HSEL_S0, HSEL_S1,
      HREADYOUT_S0, HREADYOUT_S1,
      ap_v ? $sformatf("%s#%0d", ap.tag, ap.beat) : "-",
      dp_v ? $sformatf("%s#%0d", dp.tag, dp.beat) : "-");

  // ---------------------------------------------------------------------------
  int unsigned n_mismatch = 0;
  task automatic check(bit c, string msg);
    if (!c) begin n_mismatch++; $display("MISMATCH: %s", msg); end
  endtask

  task automatic report_and_check(string tag, int n, logic write, logic [31:0] start, logic [31:0] wbase, int unsigned wait_per_beat, logic [31:0] exp_r[$]);
    int found = 0;
    foreach (recs[i]) if (recs[i].tag == tag) begin
      rec_t r = recs[i];
      $display("XFER %-22s beat %0d %s addr=%08h  A-phase@%0d..%0d  D-phase@%0d..%0d (%0d cyc)  %s",
        tag, r.beat, r.write ? "W" : "R", r.addr, r.a_first, r.a_last, r.d_first, r.d_last,
        r.d_last - r.d_first + 1, r.write ? "" : $sformatf("HRDATA=%08h", r.rdata));
      check(r.addr == start + 4 * r.beat, $sformatf("%s beat %0d: addr %08h", tag, r.beat, r.addr));
      check(r.d_last - r.d_first == wait_per_beat, $sformatf("%s beat %0d: pha du lieu %0d chu ky, ky vong %0d", tag, r.beat, r.d_last - r.d_first + 1, wait_per_beat + 1));
      if (!write) check(r.rdata == exp_r[r.beat], $sformatf("%s beat %0d: HRDATA %08h ky vong %08h", tag, r.beat, r.rdata, exp_r[r.beat]));
      found++;
    end
    check(found == n, $sformatf("%s: %0d transfer, ky vong %0d", tag, found, n));
  endtask

  string vcd_file, csv_file;
  initial begin
    logic [31:0] e[$];
    if ($value$plusargs("VCD=%s", vcd_file)) begin $dumpfile(vcd_file); $dumpvars(1, tb_ahb_lite); end
    if ($value$plusargs("CSV=%s", csv_file)) begin
      csv_fd = $fopen(csv_file, "w");
      $fdisplay(csv_fd, "cycle,HADDR,HTRANS,HWRITE,HSIZE,HBURST,HWDATA,HRDATA,HREADY,HSEL_S0,HSEL_S1,HREADYOUT_S0,HREADYOUT_S1,addr_phase,data_phase");
    end
    repeat (3) @(posedge HCLK);
    @(negedge HCLK) HRESETn = 1'b1;
    repeat (2) @(posedge HCLK);
    csv_on = 1'b1;

    // A1/A2: INCR4 ghi roi doc tren AHB2MEM (HREADYOUT = 1)
    push_burst("A1 INCR4 W S0", 32'h0000_0100, 4, 1'b1, INCR4, 32'hA100_0000); wait_idle();
    push_burst("A2 INCR4 R S0", 32'h0000_0100, 4, 1'b0, INCR4, 0);             wait_idle();
    // A3: INCR4 ghi tren S1, 1 chu ky cho moi beat
    cfg_wait = 1;
    push_burst("A3 INCR4 W S1 wait1", 32'h5000_0040, 4, 1'b1, INCR4, 32'hA300_0000); wait_idle();
    // A4: INCR4 doc tren S1, 2 chu ky cho moi beat
    cfg_wait = 2;
    push_burst("A4 INCR4 R S1 wait2", 32'h5000_0040, 4, 1'b0, INCR4, 0); wait_idle();
    // A5: ghi don S0 roi doc don S1 lien tiep (doi slave giua hai transfer), wait 1
    cfg_wait = 1;
    push_burst("A5a SINGLE W S0", 32'h0000_0200, 1, 1'b1, SINGLE, 32'hA500_0000);
    push_burst("A5b SINGLE R S1 wait1", 32'h5000_0080, 1, 1'b0, SINGLE, 0);
    wait_idle();
    csv_on = 1'b0;
    $dumpoff;

    e = '{32'hA100_0000, 32'hA100_0001, 32'hA100_0002, 32'hA100_0003};
    report_and_check("A1 INCR4 W S0", 4, 1'b1, 32'h0000_0100, 32'hA100_0000, 0, e);
    report_and_check("A2 INCR4 R S0", 4, 1'b0, 32'h0000_0100, 0, 0, e);
    e = '{32'hA300_0000, 32'hA300_0001, 32'hA300_0002, 32'hA300_0003};
    report_and_check("A3 INCR4 W S1 wait1", 4, 1'b1, 32'h5000_0040, 32'hA300_0000, 1, e);
    report_and_check("A4 INCR4 R S1 wait2", 4, 1'b0, 32'h5000_0040, 0, 2, e);
    e = '{32'hA500_0000};
    report_and_check("A5a SINGLE W S0", 1, 1'b1, 32'h0000_0200, 32'hA500_0000, 0, e);
    e = '{32'h5000_0080 ^ 32'h0F0F_0F0F};
    report_and_check("A5b SINGLE R S1 wait1", 1, 1'b0, 32'h5000_0080, 0, 1, e);
    // Kiem tra ghi vao AHB2MEM bang doc truc tiep mang nho
    for (int k = 0; k < 4; k++)
      check(uAHB2RAM.memory[(32'h100 >> 2) + k] == 32'hA100_0000 + k, $sformatf("AHB2MEM.memory[0x%0h]", 32'h100 + 4 * k));

    if (csv_fd != 0) $fclose(csv_fd);
    $display("SUMMARY transfers=%0d mismatches=%0d", recs.size(), n_mismatch);
    if (n_mismatch == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end

  initial begin
    #100us;
    $display("TIMEOUT");
    $display("FAIL");
    $finish;
  end
endmodule
`default_nettype wire
