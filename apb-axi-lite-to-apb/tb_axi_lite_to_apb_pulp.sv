// tb_axi_lite_to_apb_pulp.sv
// Testbench tu kiem tra cho axi_lite_to_apb (pulp-platform/axi v0.39.3, commit 9402c8a).
// Tham so va ban do dia chi APB lay tu pulp_soc v5.0.1 (soc_peripherals.sv dong 233-297)
// va pulpissimo hw/includes/soc_mem_map.svh dong 41-72.
// Kich thich: AXI4-Lite master dieu khien truc tiep (khong dung lop rand cua axi_test),
// APB slave mo hinh phan ung voi so chu ky cho (PREADY = 0) va PSLVERR cau hinh duoc.
// Lay mau tai canh len clk; kich thich doi tai canh xuong clk.
`timescale 1ns/1ps
`default_nettype none
`include "axi/typedef.svh"

module tb_axi_lite_to_apb_pulp #(
  parameter bit PipeReq  = 1'b1,  // nhu soc_peripherals.sv dong 282
  parameter bit PipeResp = 1'b1   // nhu soc_peripherals.sv dong 283
);
  localparam int unsigned NoApbSlaves = 11;  // soc_peripherals.sv dong 233
  localparam int unsigned NoRules     = 11;
  localparam int unsigned AW = 32;
  localparam int unsigned DW = 32;

  typedef logic [AW-1:0]   addr_t;
  typedef logic [DW-1:0]   data_t;
  typedef logic [DW/8-1:0] strb_t;
  typedef axi_pkg::xbar_rule_32_t rule_t;

  `AXI_LITE_TYPEDEF_AW_CHAN_T(aw_chan_t, addr_t)
  `AXI_LITE_TYPEDEF_W_CHAN_T(w_chan_t, data_t, strb_t)
  `AXI_LITE_TYPEDEF_B_CHAN_T(b_chan_t)
  `AXI_LITE_TYPEDEF_AR_CHAN_T(ar_chan_t, addr_t)
  `AXI_LITE_TYPEDEF_R_CHAN_T(r_chan_t, data_t)
  `AXI_LITE_TYPEDEF_REQ_T(axi_req_t, aw_chan_t, w_chan_t, ar_chan_t)
  `AXI_LITE_TYPEDEF_RESP_T(axi_resp_t, b_chan_t, r_chan_t)

  // Cung bo truong voi APB_TYPEDEF_REQ_T/RESP_T (apb/typedef.svh dong 26-41)
  typedef struct packed {
    addr_t          paddr;
    axi_pkg::prot_t pprot;
    logic           psel;
    logic           penable;
    logic           pwrite;
    data_t          pwdata;
    strb_t          pstrb;
  } apb_req_t;
  typedef struct packed {
    logic  pready;
    data_t prdata;
    logic  pslverr;
  } apb_resp_t;

  // Ban do dia chi APB cua PULPissimo (soc_mem_map.svh)
  localparam rule_t [NoRules-1:0] AddrMap = '{
    '{idx: 32'd10, start_addr: 32'h1A12_0000, end_addr: 32'h1A14_0000},  // CHIP_CTRL
    '{idx: 32'd9,  start_addr: 32'h1A11_0000, end_addr: 32'h1A12_0000},  // DEBUG
    '{idx: 32'd8,  start_addr: 32'h1A10_F000, end_addr: 32'h1A11_0000},  // VIRTUAL_STDOUT
    '{idx: 32'd7,  start_addr: 32'h1A10_C000, end_addr: 32'h1A10_D000},  // HWPE
    '{idx: 32'd6,  start_addr: 32'h1A10_B000, end_addr: 32'h1A10_C000},  // APB_TIMER
    '{idx: 32'd5,  start_addr: 32'h1A10_9000, end_addr: 32'h1A10_B000},  // INTERRUPT_CTRL
    '{idx: 32'd4,  start_addr: 32'h1A10_6000, end_addr: 32'h1A10_7000},  // SOC_EVENT_GEN
    '{idx: 32'd3,  start_addr: 32'h1A10_5000, end_addr: 32'h1A10_6000},  // ADV_TIMER
    '{idx: 32'd2,  start_addr: 32'h1A10_4000, end_addr: 32'h1A10_5000},  // SOC_CTRL
    '{idx: 32'd1,  start_addr: 32'h1A10_2000, end_addr: 32'h1A10_4000},  // UDMA
    '{idx: 32'd0,  start_addr: 32'h1A10_1000, end_addr: 32'h1A10_2000}   // GPIO
  };

  // ---------------------------------------------------------------------------
  logic clk = 1'b0;
  logic rst_n = 1'b0;
  always #5 clk = ~clk;          // chu ky 10 ns
  int unsigned cyc = 0;          // so thu tu chu ky; cap nhat sau canh len
  always @(posedge clk) cyc <= cyc + 1;

  axi_req_t  axi_req;
  axi_resp_t axi_resp;
  apb_req_t  [NoApbSlaves-1:0] apb_req;
  apb_resp_t [NoApbSlaves-1:0] apb_resp;

  // Tin hieu phang de dump VCD va ghi CSV
  logic [NoApbSlaves-1:0] psel_vec;
  logic   penable, pwrite, pready, pslverr;
  addr_t  paddr;
  data_t  pwdata, prdata;
  int     sel_idx;
  always_comb begin
    psel_vec = '0; penable = 1'b0; pwrite = 1'b0; paddr = '0; pwdata = '0;
    pready = 1'b0; prdata = '0; pslverr = 1'b0; sel_idx = -1;
    for (int i = 0; i < NoApbSlaves; i++) begin
      psel_vec[i] = apb_req[i].psel;
      if (apb_req[i].psel) begin
        sel_idx = i; penable = apb_req[i].penable; pwrite = apb_req[i].pwrite;
        paddr = apb_req[i].paddr; pwdata = apb_req[i].pwdata;
        pready = apb_resp[i].pready; prdata = apb_resp[i].prdata; pslverr = apb_resp[i].pslverr;
      end
    end
  end

  // ---------------------------------------------------------------------------
  // Mo hinh APB slave: PREADY = 0 trong cfg_wait chu ky dau cua pha ACCESS
  int unsigned cfg_wait  = 0;
  logic        cfg_err   = 1'b0;
  int unsigned acc_cnt [NoApbSlaves];
  function automatic data_t slave_rdata(addr_t a);
    return a ^ 32'hA5A5_0000;
  endfunction
  for (genvar i = 0; i < NoApbSlaves; i++) begin : gen_slv
    always_comb begin
      apb_resp[i].pready  = apb_req[i].psel & apb_req[i].penable & (acc_cnt[i] >= cfg_wait);
      apb_resp[i].prdata  = (apb_req[i].psel & apb_req[i].penable & ~apb_req[i].pwrite)
                            ? slave_rdata(apb_req[i].paddr) : '0;
      apb_resp[i].pslverr = apb_req[i].psel & apb_req[i].penable & (acc_cnt[i] >= cfg_wait) & cfg_err;
    end
    always @(posedge clk) begin
      if (apb_req[i].psel && apb_req[i].penable && !apb_resp[i].pready) acc_cnt[i] <= acc_cnt[i] + 1;
      else acc_cnt[i] <= 0;
    end
  end

  // ---------------------------------------------------------------------------
  // DUT
  axi_lite_to_apb #(
    .NoApbSlaves      ( NoApbSlaves ),
    .NoRules          ( NoRules     ),
    .AddrWidth        ( AW          ),
    .DataWidth        ( DW          ),
    .PipelineRequest  ( PipeReq     ),
    .PipelineResponse ( PipeResp    ),
    .axi_lite_req_t   ( axi_req_t   ),
    .axi_lite_resp_t  ( axi_resp_t  ),
    .apb_req_t        ( apb_req_t   ),
    .apb_resp_t       ( apb_resp_t  ),
    .rule_t           ( rule_t      )
  ) i_dut (
    .clk_i           ( clk      ),
    .rst_ni          ( rst_n    ),
    .axi_lite_req_i  ( axi_req  ),
    .axi_lite_resp_o ( axi_resp ),
    .apb_req_o       ( apb_req  ),
    .apb_resp_i      ( apb_resp ),
    .addr_map_i      ( AddrMap  )
  );

  // ---------------------------------------------------------------------------
  // Monitor APB: dem chu ky SETUP/ACCESS trong cua so mot giao dich
  int unsigned n_setup, n_access, c_setup, c_access_last, n_psel_cycles;
  addr_t       mon_paddr;
  data_t       mon_pwdata;
  logic        mon_pwrite;
  int          mon_idx;
  logic        mon_paddr_stable;
  task automatic mon_clear();
    n_setup = 0; n_access = 0; c_setup = 0; c_access_last = 0; n_psel_cycles = 0;
    mon_paddr = '0; mon_pwdata = '0; mon_pwrite = 1'b0; mon_idx = -1; mon_paddr_stable = 1'b1;
  endtask
  always @(posedge clk) begin
    if (|psel_vec) begin
      n_psel_cycles++;
      if (!penable) begin
        n_setup++; c_setup = cyc; mon_paddr = paddr; mon_pwdata = pwdata;
        mon_pwrite = pwrite; mon_idx = sel_idx;
      end else begin
        n_access++; c_access_last = cyc;
        if (paddr !== mon_paddr || pwrite !== mon_pwrite) mon_paddr_stable = 1'b0;
      end
    end
  end

  // ---------------------------------------------------------------------------
  // Ghi CSV theo chu ky (chi trong cua so cac giao dich co huong)
  int  csv_fd = 0;
  bit  csv_on = 1'b0;
  always @(posedge clk) begin
    if (csv_on && csv_fd != 0)
      $fdisplay(csv_fd, "%0d,%0d,%0d,%08h,%0d,%0d,%08h,%0d,%0d,%0d,%0d,%0d,%08h,%0d,%0d,%08h,%0d,%03h,%0d,%0d,%08h,%08h,%0d,%08h,%0d",
        cyc, axi_req.aw_valid, axi_resp.aw_ready, axi_req.aw.addr,
        axi_req.w_valid, axi_resp.w_ready, axi_req.w.data,
        axi_resp.b_valid, axi_req.b_ready, axi_resp.b.resp,
        axi_req.ar_valid, axi_resp.ar_ready, axi_req.ar.addr,
        axi_resp.r_valid, axi_req.r_ready, axi_resp.r.data, axi_resp.r.resp,
        psel_vec, penable, pwrite, paddr, pwdata, pready, prdata, pslverr);
  end

  // ---------------------------------------------------------------------------
  // AXI4-Lite master
  int unsigned n_txn = 0, n_mismatch = 0;
  task automatic check(bit cond, string msg);
    if (!cond) begin
      n_mismatch++;
      $display("MISMATCH t=%0t cyc=%0d: %s", $time, cyc, msg);
    end
  endtask

  // Ket qua do cua giao dich vua chay
  int unsigned r_c_valid, r_c_hs, r_c_resp;

  task automatic axi_write(input addr_t a, input data_t d, output axi_pkg::resp_t resp);
    bit got;
    @(negedge clk);
    mon_clear();
    axi_req.aw = '{addr: a, prot: 3'b000};
    axi_req.w  = '{data: d, strb: 4'hF};
    axi_req.aw_valid = 1'b1; axi_req.w_valid = 1'b1; axi_req.b_ready = 1'b1;
    r_c_valid = cyc;
    do @(posedge clk); while (!(axi_resp.aw_ready && axi_resp.w_ready));
    r_c_hs = cyc;
    // B co the hop le ngay trong chu ky bat tay (cau hinh fall-through, DECERR)
    got = axi_resp.b_valid;
    if (got) begin r_c_resp = cyc; resp = axi_resp.b.resp; end
    @(negedge clk);
    axi_req.aw_valid = 1'b0; axi_req.w_valid = 1'b0;
    if (!got) begin
      do @(posedge clk); while (!axi_resp.b_valid);
      r_c_resp = cyc; resp = axi_resp.b.resp;
      @(negedge clk);
    end
    n_txn++;
  endtask

  task automatic axi_read(input addr_t a, output data_t d, output axi_pkg::resp_t resp);
    bit got;
    @(negedge clk);
    mon_clear();
    axi_req.ar = '{addr: a, prot: 3'b000};
    axi_req.ar_valid = 1'b1; axi_req.r_ready = 1'b1;
    r_c_valid = cyc;
    do @(posedge clk); while (!axi_resp.ar_ready);
    r_c_hs = cyc;
    got = axi_resp.r_valid;
    if (got) begin r_c_resp = cyc; resp = axi_resp.r.resp; d = axi_resp.r.data; end
    @(negedge clk);
    axi_req.ar_valid = 1'b0;
    if (!got) begin
      do @(posedge clk); while (!axi_resp.r_valid);
      r_c_resp = cyc; resp = axi_resp.r.resp; d = axi_resp.r.data;
      @(negedge clk);
    end
    n_txn++;
  endtask

  // Tra index slave tu dia chi theo ban do
  function automatic int exp_idx(addr_t a);
    for (int r = 0; r < NoRules; r++)
      if (a >= AddrMap[r].start_addr && a < AddrMap[r].end_addr) return AddrMap[r].idx;
    return -1;
  endfunction

  string log_line;
  task automatic report(string name);
    $display("TXN %-28s hs@%0d setup@%0d n_setup=%0d n_access=%0d resp@%0d  lat(hs->resp)=%0d  paddr=%08h",
      name, r_c_hs, c_setup, n_setup, n_access, r_c_resp, r_c_resp - r_c_hs, mon_paddr);
  endtask

  // Mot giao dich ghi co kiem tra
  task automatic do_write(string name, addr_t a, data_t d, int unsigned w, bit e);
    axi_pkg::resp_t rsp;
    int ei;
    cfg_wait = w; cfg_err = e;
    axi_write(a, d, rsp);
    ei = exp_idx(a);
    report(name);
    if (ei < 0) begin
      check(n_psel_cycles == 0, $sformatf("%s: PSEL bat khi dia chi ngoai map", name));
      check(rsp == axi_pkg::RESP_DECERR, $sformatf("%s: resp=%0d, ky vong DECERR", name, rsp));
    end else begin
      check(n_setup == 1, $sformatf("%s: n_setup=%0d", name, n_setup));
      check(n_access == w + 1, $sformatf("%s: n_access=%0d, ky vong %0d", name, n_access, w + 1));
      check(c_access_last == c_setup + w + 1, $sformatf("%s: ACCESS khong lien sau SETUP", name));
      check(mon_idx == ei, $sformatf("%s: psel idx=%0d, ky vong %0d", name, mon_idx, ei));
      check(mon_paddr === a, $sformatf("%s: paddr=%08h, ky vong %08h (32 bit)", name, mon_paddr, a));
      check(mon_pwdata === d, $sformatf("%s: pwdata=%08h", name, mon_pwdata));
      check(mon_pwrite === 1'b1, $sformatf("%s: pwrite=0", name));
      check(mon_paddr_stable, $sformatf("%s: PADDR/PWRITE doi trong ACCESS", name));
      check(rsp == (e ? axi_pkg::RESP_SLVERR : axi_pkg::RESP_OKAY),
            $sformatf("%s: resp=%0d, ky vong %0d", name, rsp, e ? 2 : 0));
    end
    cfg_wait = 0; cfg_err = 1'b0;
  endtask

  task automatic do_read(string name, addr_t a, int unsigned w, bit e);
    axi_pkg::resp_t rsp;
    data_t d;
    int ei;
    cfg_wait = w; cfg_err = e;
    axi_read(a, d, rsp);
    ei = exp_idx(a);
    report(name);
    $display("    rdata=%08h resp=%0d", d, rsp);
    if (ei < 0) begin
      check(n_psel_cycles == 0, $sformatf("%s: PSEL bat khi dia chi ngoai map", name));
      check(rsp == axi_pkg::RESP_DECERR, $sformatf("%s: resp=%0d, ky vong DECERR", name, rsp));
      check(d == 32'hDEA1_10C8, $sformatf("%s: rdata=%08h, ky vong DEA110C8", name, d));
    end else begin
      check(n_setup == 1, $sformatf("%s: n_setup=%0d", name, n_setup));
      check(n_access == w + 1, $sformatf("%s: n_access=%0d, ky vong %0d", name, n_access, w + 1));
      check(mon_idx == ei, $sformatf("%s: psel idx=%0d, ky vong %0d", name, mon_idx, ei));
      check(mon_paddr === a, $sformatf("%s: paddr=%08h, ky vong %08h (32 bit)", name, mon_paddr, a));
      check(mon_pwrite === 1'b0, $sformatf("%s: pwrite=1", name));
      check(mon_paddr_stable, $sformatf("%s: PADDR/PWRITE doi trong ACCESS", name));
      check(d === slave_rdata(a), $sformatf("%s: rdata=%08h, ky vong %08h", name, d, slave_rdata(a)));
      check(rsp == (e ? axi_pkg::RESP_SLVERR : axi_pkg::RESP_OKAY),
            $sformatf("%s: resp=%0d, ky vong %0d", name, rsp, e ? 2 : 0));
    end
    cfg_wait = 0; cfg_err = 1'b0;
  endtask

  // ---------------------------------------------------------------------------
  string vcd_file, csv_file;
  int unsigned seed;
  initial begin
    axi_req = '0;
    for (int i = 0; i < NoApbSlaves; i++) acc_cnt[i] = 0;
    if (!$value$plusargs("SEED=%d", seed)) seed = 1;
    void'($urandom(seed));
    if ($value$plusargs("VCD=%s", vcd_file)) begin
      $dumpfile(vcd_file);
      $dumpvars(1, tb_axi_lite_to_apb_pulp);
    end
    if ($value$plusargs("CSV=%s", csv_file)) begin
      csv_fd = $fopen(csv_file, "w");
      $fdisplay(csv_fd, "cycle,aw_valid,aw_ready,aw_addr,w_valid,w_ready,w_data,b_valid,b_ready,b_resp,ar_valid,ar_ready,ar_addr,r_valid,r_ready,r_data,r_resp,psel_vec,penable,pwrite,paddr,pwdata,pready,prdata,pslverr");
    end
    $display("CONFIG PipelineRequest=%0d PipelineResponse=%0d NoApbSlaves=%0d SEED=%0d", PipeReq, PipeResp, NoApbSlaves, seed);
    repeat (5) @(posedge clk);
    @(negedge clk) rst_n = 1'b1;
    repeat (2) @(posedge clk);

    // --- Giao dich co huong (ghi vao CSV/VCD) ---
    csv_on = 1'b1;
    do_write("T1 write GPIO",            32'h1A10_1004, 32'hCAFE_F00D, 0, 1'b0);
    do_read ("T2 read UDMA",             32'h1A10_2008,                0, 1'b0);
    do_write("T3 write SOC_CTRL wait=1", 32'h1A10_4010, 32'h0000_00A5, 1, 1'b0);
    do_read ("T4 read SOC_CTRL wait=1",  32'h1A10_4010,                1, 1'b0);
    do_read ("T5 read TIMER pslverr",    32'h1A10_B000,                0, 1'b1);
    do_write("T6 write TIMER pslverr",   32'h1A10_B004, 32'h1234_5678, 0, 1'b1);
    do_read ("T7 read unmapped",         32'h1A10_8000,                0, 1'b0);
    do_write("T8 write unmapped",        32'h1A10_7FFC, 32'hFFFF_FFFF, 0, 1'b0);
    do_read ("T9 read CHIP_CTRL top",    32'h1A13_FFFC,                0, 1'b0);
    repeat (2) @(posedge clk);
    csv_on = 1'b0;
    $dumpoff;

    // --- Quet ngau nhien: moi slave, dia chi dau/cuoi vung, wait 0..2, loi ngau nhien ---
    for (int r = 0; r < NoRules; r++) begin
      addr_t lo, hi;
      lo = AddrMap[r].start_addr; hi = AddrMap[r].end_addr - 4;
      do_write($sformatf("S write idx%0d lo", AddrMap[r].idx), lo, $urandom, $urandom_range(0, 2), 1'($urandom_range(0, 1)));
      do_read ($sformatf("S read  idx%0d lo", AddrMap[r].idx), lo,          $urandom_range(0, 2), 1'($urandom_range(0, 1)));
      do_write($sformatf("S write idx%0d hi", AddrMap[r].idx), hi, $urandom, $urandom_range(0, 2), 1'($urandom_range(0, 1)));
      do_read ($sformatf("S read  idx%0d hi", AddrMap[r].idx), hi,          $urandom_range(0, 2), 1'($urandom_range(0, 1)));
    end
    do_read("S read below map", 32'h1A10_0FFC, 0, 1'b0);
    do_read("S read above map", 32'h1A14_0000, 0, 1'b0);

    if (csv_fd != 0) $fclose(csv_fd);
    $display("SUMMARY transactions=%0d mismatches=%0d", n_txn, n_mismatch);
    if (n_mismatch == 0) $display("PASS");
    else                 $display("FAIL");
    $finish;
  end

  initial begin
    #200us;
    $display("TIMEOUT");
    $display("FAIL");
    $finish;
  end
endmodule
`default_nettype wire
