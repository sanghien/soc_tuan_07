// tb_axi_burst.sv
// Burst AXI4 (FIXED, INCR, WRAP) tren axi_sim_mem
// (pulp-platform/axi v0.39.3, commit 9402c8a), master AXI4 viet trong tb. Dia chi tung beat do mo hinh tinh bang
// axi_pkg::beat_addr (axi_sim_mem.sv) duoc lay tu cong monitor mon_w_*/mon_r_* va so voi
// cong thuc cua dac ta AXI (IHI 0022, muc A3.4.2 "Burst address") cai dat doc lap trong tb.
`timescale 1ns/1ps
`default_nettype none
`include "axi/typedef.svh"
`include "axi/assign.svh"

module tb_axi_burst;
  localparam int unsigned AW = 32, DW = 32, IW = 4, UW = 1;
  localparam time TA = 2ns, TT = 8ns;
  typedef logic [AW-1:0]   addr_t;
  typedef logic [DW-1:0]   data_t;
  typedef logic [IW-1:0]   id_t;
  typedef logic [DW/8-1:0] strb_t;
  typedef logic [UW-1:0]   user_t;
  `AXI_TYPEDEF_ALL(axi, addr_t, id_t, data_t, strb_t, user_t)

  logic clk = 1'b0, rst_n = 1'b0;
  always #5 clk = ~clk;
  int unsigned cyc = 0;
  always @(posedge clk) cyc <= cyc + 1;

  // axi_test.sv (axi_driver) khong dich duoc bang Verilator 5.028 (semaphore, mailbox,
  // virtual interface khong gan) -> master AXI4 viet truc tiep trong tb.
  // TA/TT: ApplDelay/AcqDelay cua axi_sim_mem (doi ready/valid tai canh len + 2 ns, doc tai + 8 ns).
  axi_req_t  req;
  axi_resp_t rsp;
  logic                 mon_w_valid, mon_r_valid, mon_w_last, mon_r_last;
  addr_t                mon_w_addr, mon_r_addr;
  data_t                mon_w_data, mon_r_data;
  axi_pkg::len_t        mon_w_cnt, mon_r_cnt;

  axi_sim_mem #(
    .AddrWidth (AW), .DataWidth (DW), .IdWidth (IW), .UserWidth (UW),
    .axi_req_t (axi_req_t), .axi_rsp_t (axi_resp_t),
    .UninitializedData ("zeros"),
    .ApplDelay (TA), .AcqDelay (TT)
  ) i_mem (
    .clk_i (clk), .rst_ni (rst_n),
    .axi_req_i (req), .axi_rsp_o (rsp),
    .mon_w_valid_o (mon_w_valid), .mon_w_addr_o (mon_w_addr), .mon_w_data_o (mon_w_data),
    .mon_w_id_o (), .mon_w_user_o (), .mon_w_beat_count_o (mon_w_cnt), .mon_w_last_o (mon_w_last),
    .mon_r_valid_o (mon_r_valid), .mon_r_addr_o (mon_r_addr), .mon_r_data_o (mon_r_data),
    .mon_r_id_o (), .mon_r_user_o (), .mon_r_beat_count_o (mon_r_cnt), .mon_r_last_o (mon_r_last)
  );

  // ---------------------------------------------------------------------------
  // Cong thuc dac ta (IHI 0022, A3.4.2), cai dat doc lap voi axi_pkg
  function automatic addr_t spec_addr(addr_t start, int unsigned size, int unsigned len, logic [1:0] burst, int unsigned n);
    int unsigned nb = 1 << size;          // Number_Bytes
    int unsigned bl = len + 1;            // Burst_Length
    addr_t aligned = (start / nb) * nb;   // Aligned_Address
    addr_t wb = (start / (nb * bl)) * (nb * bl);  // Wrap_Boundary
    addr_t a;
    if (burst == axi_pkg::BURST_FIXED || n == 0) return start;
    a = aligned + n * nb;                 // Address_N = Aligned_Address + (N-1) x Number_Bytes
    if (burst == axi_pkg::BURST_WRAP && a >= wb + nb * bl) a = a - nb * bl;
    return a;
  endfunction

  // ---------------------------------------------------------------------------
  // Monitor beat: ghi nhan chu ky handshake va dia chi tung beat
  int unsigned n_mismatch = 0, n_beats = 0, n_bursts = 0;
  task automatic check(bit c, string msg);
    if (!c) begin n_mismatch++; $display("MISMATCH cyc=%0d: %s", cyc, msg); end
  endtask

  // Chu ky handshake trong burst hien tai
  int unsigned c_aw, c_ar, c_b, c_w[$], c_r[$];
  addr_t       a_w[$], a_r[$];
  data_t       d_r[$];
  always @(posedge clk) begin
    if (req.aw_valid && rsp.aw_ready) c_aw = cyc;
    if (req.ar_valid && rsp.ar_ready) c_ar = cyc;
    if (req.w_valid && rsp.w_ready) c_w.push_back(cyc);
    if (rsp.r_valid && req.r_ready) begin c_r.push_back(cyc); d_r.push_back(rsp.r.data); end
    if (rsp.b_valid && req.b_ready) c_b = cyc;
    // Dia chi beat do axi_sim_mem tinh (axi_pkg::beat_addr, axi_sim_mem.sv dong 158 va 230):
    // doc bien noi i_mem.mon_w / i_mem.mon_r (monitor_t, dong 105-113). Gia tri gan o canh len +
    // AcqDelay (W) hoac + ApplDelay (R), nen lay mau o canh len ke tiep ung voi beat bat tay o canh do.
    // Cong mon_*_o (gan bang '<= #(ApplDelay)', dong 317-330) cho gia tri sai tren Verilator 5.028.
    if (i_mem.mon_w.valid) a_w.push_back(i_mem.mon_w.addr);
    if (i_mem.mon_r.valid && req.r_ready) a_r.push_back(i_mem.mon_r.addr);
  end

  // +DEBUG: in thoi diem doi cua valid/ready
  bit dbg = 1'b0;
  initial dbg = $test$plusargs("DEBUG");
  always @(req.aw_valid or rsp.aw_ready or req.w_valid or rsp.w_ready or clk)
    if (dbg && $time < 200ns) $display("DBG t=%0t clk=%b aw_valid=%b aw_ready=%b w_valid=%b w_ready=%b", $time, clk, req.aw_valid, rsp.aw_ready, req.w_valid, rsp.w_ready);

  // CSV theo chu ky
  int csv_fd = 0;
  bit csv_on = 1'b0;
  always @(posedge clk) if (csv_on && csv_fd != 0)
    $fdisplay(csv_fd, "%0d,%0d,%0d,%08h,%0d,%0d,%0d,%0d,%0d,%08h,%01h,%0d,%0d,%0d,%0d,%0d,%0d,%08h,%0d,%0d,%0d,%0d,%08h,%0d,%0d,%08h,%0d,%08h",
      cyc,
      req.aw_valid, rsp.aw_ready, req.aw.addr, req.aw.len, req.aw.size, req.aw.burst,
      req.w_valid, rsp.w_ready, req.w.data, req.w.strb, req.w.last,
      rsp.b_valid, req.b_ready,
      req.ar_valid, rsp.ar_ready, req.ar.len, req.ar.addr, req.ar.burst,
      rsp.r_valid, req.r_ready, rsp.r.last, rsp.r.data,
      i_mem.mon_w.valid, i_mem.mon_r.valid, i_mem.mon_w.addr, i_mem.mon_w.beat_count, i_mem.mon_r.addr);

  // ---------------------------------------------------------------------------
  // size = do rong bus (4 byte): beat N hop le tu byte (Address_N mod 4) toi byte 3 (A3.4.3)
  function automatic strb_t beat_strb(addr_t start, int unsigned size, int unsigned len, logic [1:0] burst, int unsigned n);
    addr_t a = spec_addr(start, size, len, burst, n);
    strb_t s = '0;
    for (int b = 0; b < DW/8; b++) if (b >= int'(a % (DW/8))) s[b] = 1'b1;
    return s;
  endfunction

  function automatic data_t beat_data(int unsigned bid, int unsigned n);
    return 32'hB000_0000 | (bid << 16) | (n << 8) | 8'h5A;
  endfunction

  // Master AXI4: kich thich doi tai canh xuong; handshake xac dinh tai canh len
  // (valid && ready lay mau truoc canh len). axi_sim_mem doi ready tai canh len + ApplDelay
  // va doc valid tai canh len + AcqDelay, nen kich thich tai canh xuong khong co tranh chap.
  task automatic send_aw(id_t id, addr_t a, int unsigned len, logic [1:0] burst);
    @(negedge clk);
    req.aw.id = id; req.aw.addr = a; req.aw.len = axi_pkg::len_t'(len);
    req.aw.size = 3'd2; req.aw.burst = burst; req.aw_valid = 1'b1;
    do @(posedge clk); while (!rsp.aw_ready);
    @(negedge clk) req.aw_valid = 1'b0;
  endtask
  // Gui ca burst W lien tiep, moi chu ky mot beat khi w_ready = 1
  task automatic send_w_burst(int unsigned bid, addr_t start, int unsigned len, logic [1:0] burst);
    for (int n = 0; n <= len; n++) begin
      @(negedge clk);
      req.w.data = beat_data(bid, n); req.w.strb = beat_strb(start, 2, len, burst, n);
      req.w.last = (n == len); req.w_valid = 1'b1;
      do @(posedge clk); while (!rsp.w_ready);
    end
    @(negedge clk) begin req.w_valid = 1'b0; req.w.last = 1'b0; end
  endtask
  task automatic recv_b(output axi_pkg::resp_t r);
    @(negedge clk) req.b_ready = 1'b1;
    do @(posedge clk); while (!rsp.b_valid);
    r = rsp.b.resp;
    @(negedge clk) req.b_ready = 1'b0;
  endtask
  task automatic send_ar(id_t id, addr_t a, int unsigned len, logic [1:0] burst);
    @(negedge clk);
    req.ar.id = id; req.ar.addr = a; req.ar.len = axi_pkg::len_t'(len);
    req.ar.size = 3'd2; req.ar.burst = burst; req.ar_valid = 1'b1;
    do @(posedge clk); while (!rsp.ar_ready);
    @(negedge clk) req.ar_valid = 1'b0;
  endtask

  function automatic string qstr(int unsigned q[$]);
    string r = "";
    foreach (q[k]) r = {r, (k ? "," : ""), $sformatf("%0d", q[k])};
    return r;
  endfunction

  task automatic run_write(string name, int unsigned bid, addr_t start, int unsigned len, logic [1:0] burst);
    axi_pkg::resp_t bresp;
    c_w.delete(); a_w.delete();
    @(posedge clk);
    fork
      send_aw(id_t'(bid), start, len, burst);
      send_w_burst(bid, start, len, burst);
    join
    recv_b(bresp);
    repeat (2) @(posedge clk);   // cho mon_w (tre 1 chu ky)
    n_bursts++;
    $display("BURST %-22s W  AW@%0d  W@%s  B@%0d  bresp=%0d", name, c_aw, qstr(c_w), c_b, bresp);
    check(bresp == axi_pkg::RESP_OKAY, {name, ": bresp"});
    check(c_w.size() == len + 1, $sformatf("%s: %0d W beat", name, c_w.size()));
    check(a_w.size() == len + 1, $sformatf("%s: %0d mon_w beat", name, a_w.size()));
    for (int n = 0; n <= len && n < a_w.size(); n++) begin
      addr_t s = spec_addr(start, 2, len, burst, n);
      addr_t p = addr_t'(axi_pkg::beat_addr(start, 3'd2, axi_pkg::len_t'(len), burst, n));
      $display("    beat %0d  rtl_addr=%08h  axi_pkg::beat_addr=%08h  spec=%08h  strb=%04b", n, a_w[n], p, s, beat_strb(start, 2, len, burst, n));
      check(a_w[n] == s && p == s, $sformatf("%s beat %0d: rtl %08h pkg %08h spec %08h", name, n, a_w[n], p, s));
      n_beats++;
    end
  endtask

  // Doc burst; exp_data[n] la du lieu ky vong cua beat n (bo qua byte ngoai strb)
  task automatic run_read(string name, int unsigned bid, addr_t start, int unsigned len, logic [1:0] burst, data_t exp_data[$]);
    data_t rd; axi_pkg::resp_t rr; logic rl;
    int unsigned nr;
    c_r.delete(); a_r.delete(); d_r.delete();
    @(posedge clk);
    req.r_ready = 1'b1;     // RREADY = 1 suot burst
    send_ar(id_t'(bid), start, len, burst);
    nr = 0;
    while (nr <= len) begin
      @(posedge clk);
      if (rsp.r_valid) begin
        check(rsp.r.resp == axi_pkg::RESP_OKAY, {name, ": rresp"});
        if (nr == len) check(rsp.r.last == 1'b1, {name, ": thieu rlast"});
        else           check(rsp.r.last == 1'b0, {name, ": rlast som"});
        nr++;
      end
    end
    @(negedge clk) req.r_ready = 1'b0;
    repeat (2) @(posedge clk);
    n_bursts++;
    $display("BURST %-22s R  AR@%0d  R@%s", name, c_ar, qstr(c_r));
    check(a_r.size() == len + 1, $sformatf("%s: %0d mon_r beat", name, a_r.size()));
    for (int n = 0; n <= len && n < a_r.size(); n++) begin
      addr_t s = spec_addr(start, 2, len, burst, n);
      strb_t m = beat_strb(start, 2, len, burst, n);
      data_t mask;
      for (int b = 0; b < 4; b++) mask[b*8 +: 8] = {8{m[b]}};
      $display("    beat %0d  rtl_addr=%08h  spec=%08h  rdata=%08h  exp=%08h (mask %08h)", n, a_r[n], s, d_r[n], exp_data[n], mask);
      check(a_r[n] == s, $sformatf("%s beat %0d: rtl %08h spec %08h", name, n, a_r[n], s));
      check((d_r[n] & mask) == (exp_data[n] & mask), $sformatf("%s beat %0d: rdata %08h exp %08h", name, n, d_r[n], exp_data[n]));
      n_beats++;
    end
  endtask

  // ---------------------------------------------------------------------------
  string vcd_file, csv_file;
  int unsigned seed;
  initial begin
    data_t e[$];
    if (!$value$plusargs("SEED=%d", seed)) seed = 1;
    if ($value$plusargs("VCD=%s", vcd_file)) begin $dumpfile(vcd_file); $dumpvars(1, tb_axi_burst); end
    if ($value$plusargs("CSV=%s", csv_file)) begin
      csv_fd = $fopen(csv_file, "w");
      $fdisplay(csv_fd, "cycle,aw_valid,aw_ready,aw_addr,aw_len,aw_size,aw_burst,w_valid,w_ready,w_data,w_strb,w_last,b_valid,b_ready,ar_valid,ar_ready,ar_len,ar_addr,ar_burst,r_valid,r_ready,r_last,r_data,mon_w_valid,mon_r_valid,mon_w_addr,mon_w_beat,mon_r_addr");
    end
    $display("CONFIG AW=%0d DW=%0d size=2 (4 byte/beat) TA=%0t TT=%0t SEED=%0d", AW, DW, TA, TT, seed);
    req = '0;
    repeat (5) @(posedge clk);
    @(negedge clk) rst_n = 1'b1;
    repeat (2) @(posedge clk);

    csv_on = 1'b1;
    // Ghi
    run_write("W1 single INCR len0",  1, 32'h0000_1000, 0, axi_pkg::BURST_INCR);
    run_write("W2 INCR4 @2000",       2, 32'h0000_2000, 3, axi_pkg::BURST_INCR);
    run_write("W3 WRAP4 @300C",       3, 32'h0000_300C, 3, axi_pkg::BURST_WRAP);
    run_write("W4 FIXED4 @4000",      4, 32'h0000_4000, 3, axi_pkg::BURST_FIXED);
    run_write("W5 INCR4 @5006 unal",  5, 32'h0000_5006, 3, axi_pkg::BURST_INCR);
    // Doc lai cung burst
    e = '{beat_data(1, 0)};
    run_read("R1 single INCR len0", 1, 32'h0000_1000, 0, axi_pkg::BURST_INCR, e);
    e = '{beat_data(2, 0), beat_data(2, 1), beat_data(2, 2), beat_data(2, 3)};
    run_read("R2 INCR4 @2000",      2, 32'h0000_2000, 3, axi_pkg::BURST_INCR, e);
    e = '{beat_data(3, 0), beat_data(3, 1), beat_data(3, 2), beat_data(3, 3)};
    run_read("R3 WRAP4 @300C",      3, 32'h0000_300C, 3, axi_pkg::BURST_WRAP, e);
    csv_on = 1'b0;
    $dumpoff;
    // WRAP4 ghi tai 0x300C: beat0->300C, beat1->3000, beat2->3004, beat3->3008.
    // Doc INCR4 tu 0x3000 phai tra beat1, beat2, beat3, beat0.
    e = '{beat_data(3, 1), beat_data(3, 2), beat_data(3, 3), beat_data(3, 0)};
    run_read("R3b INCR4 @3000",     3, 32'h0000_3000, 3, axi_pkg::BURST_INCR, e);
    // FIXED4: ca 4 beat ghi cung dia chi, du lieu cuoi cung con lai
    e = '{beat_data(4, 3), beat_data(4, 3), beat_data(4, 3), beat_data(4, 3)};
    run_read("R4 FIXED4 @4000",     4, 32'h0000_4000, 3, axi_pkg::BURST_FIXED, e);
    e = '{beat_data(5, 0), beat_data(5, 1), beat_data(5, 2), beat_data(5, 3)};
    run_read("R5 INCR4 @5006 unal", 5, 32'h0000_5006, 3, axi_pkg::BURST_INCR, e);
    // Quet: WRAP2/4/8/16 va INCR1..16 tai cac dia chi bat dau khac nhau, chi so dia chi
    for (int k = 0; k < 4; k++) begin
      automatic int unsigned len = (2 << k) - 1;   // 1, 3, 7, 15
      for (int off = 0; off < (len + 1); off += 1 + k) begin
        automatic addr_t st = 32'h0001_0000 + (k << 12) + off * 4;
        run_write($sformatf("S WRAP%0d +%0d", len + 1, off), 6, st, len, axi_pkg::BURST_WRAP);
      end
    end
    for (int len = 0; len < 16; len++)
      run_write($sformatf("S INCR%0d", len + 1), 7, 32'h0002_0000 + len * 64 + 4 * (len % 3), len, axi_pkg::BURST_INCR);

    if (csv_fd != 0) $fclose(csv_fd);
    $display("SUMMARY bursts=%0d beats=%0d mismatches=%0d", n_bursts, n_beats, n_mismatch);
    if (n_mismatch == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end

  initial begin
    #500us;
    $display("TIMEOUT");
    $display("FAIL");
    $finish;
  end
endmodule
`default_nettype wire
