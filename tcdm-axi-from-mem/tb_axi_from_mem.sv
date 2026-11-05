// tb_axi_from_mem.sv
// Cau TCDM/mem (req/gnt/rvalid) -> AXI4 cua PULPissimo: axi_from_mem (pulp-platform/axi v0.39.3,
// commit 9402c8a) voi tham so nhu pulp_soc v5.0.1 soc_interconnect.sv dong 252-276:
// MemAddrWidth = AxiAddrWidth = DataWidth = 32, MaxRequests = 2, AxiProt = 0,
// AXI_MASTER_ID_WIDTH = 1 (dong 43).
// Master TCDM va AXI slave (do tre phan hoi, ready, loi cau hinh duoc) viet trong tb.
// Kich thich doi tai canh xuong; lay mau tai canh len.
`timescale 1ns/1ps
`default_nettype none
`include "axi/typedef.svh"

module tb_axi_from_mem;
  localparam int unsigned AW = 32, DW = 32, IW = 1, UW = 1;
  localparam int unsigned MaxRequests = 2;
  typedef logic [AW-1:0]   addr_t;
  typedef logic [DW-1:0]   data_t;
  typedef logic [DW/8-1:0] strb_t;
  typedef logic [IW-1:0]   id_t;
  typedef logic [UW-1:0]   user_t;
  `AXI_TYPEDEF_ALL(axi, addr_t, id_t, data_t, strb_t, user_t)

  logic clk = 1'b0, rst_n = 1'b0;
  always #5 clk = ~clk;
  int unsigned cyc = 0;
  always @(posedge clk) cyc <= cyc + 1;

  // Phia mem (TCDM)
  logic  mem_req = 1'b0, mem_we = 1'b0;
  addr_t mem_addr = '0;
  data_t mem_wdata = '0;
  strb_t mem_be = '0;
  logic  mem_gnt, mem_rsp_valid, mem_rsp_error;
  data_t mem_rsp_rdata;
  axi_req_t  axi_req;
  axi_resp_t axi_rsp;

  axi_from_mem #(
    .MemAddrWidth ( 32          ),
    .AxiAddrWidth ( 32          ),
    .DataWidth    ( 32          ),
    .MaxRequests  ( MaxRequests ),
    .AxiProt      ( 3'b0        ),
    .axi_req_t    ( axi_req_t   ),
    .axi_rsp_t    ( axi_resp_t  )
  ) i_dut (
    .clk_i           ( clk           ),
    .rst_ni          ( rst_n         ),
    .mem_req_i       ( mem_req       ),
    .mem_addr_i      ( mem_addr      ),
    .mem_we_i        ( mem_we        ),
    .mem_wdata_i     ( mem_wdata     ),
    .mem_be_i        ( mem_be        ),
    .mem_gnt_o       ( mem_gnt       ),
    .mem_rsp_valid_o ( mem_rsp_valid ),
    .mem_rsp_rdata_o ( mem_rsp_rdata ),
    .mem_rsp_error_o ( mem_rsp_error ),
    .slv_aw_cache_i  ( '0            ),
    .slv_ar_cache_i  ( '0            ),
    .axi_req_o       ( axi_req       ),
    .axi_rsp_i       ( axi_rsp       )
  );

  // ---------------------------------------------------------------------------
  // AXI slave trong tb: ready theo cau hinh, phan hoi sau cfg_lat chu ky
  int unsigned cfg_lat = 1;           // R/B hop le tai chu ky (handshake + cfg_lat)
  bit          cfg_ar_ready = 1, cfg_aw_ready = 1, cfg_w_ready = 1;
  axi_pkg::resp_t cfg_resp = axi_pkg::RESP_OKAY;
  typedef struct { int unsigned due; data_t data; axi_pkg::resp_t resp; } rsp_ent_t;
  rsp_ent_t r_q[$], b_q[$];
  logic [7:0] smem [addr_t];
  int unsigned n_ar = 0, n_aw = 0, n_w = 0, n_bad_ax = 0;
  addr_t aw_pend[$];
  data_t w_pend_d[$];
  strb_t w_pend_s[$];

  function automatic data_t smem_read(addr_t a);
    data_t d;
    for (int b = 0; b < 4; b++) begin
      addr_t ba = {a[31:2], 2'b00} + b;
      d[b*8 +: 8] = smem.exists(ba) ? smem[ba] : 8'(ba ^ 8'h3C);
    end
    return d;
  endfunction

  always @(negedge clk) begin
    axi_rsp.ar_ready = cfg_ar_ready;
    axi_rsp.aw_ready = cfg_aw_ready;
    axi_rsp.w_ready  = cfg_w_ready;
    axi_rsp.r_valid  = (r_q.size() > 0) && (r_q[0].due <= cyc);
    axi_rsp.r        = '0;
    if (axi_rsp.r_valid) begin
      axi_rsp.r.data = r_q[0].data; axi_rsp.r.resp = r_q[0].resp; axi_rsp.r.last = 1'b1;
    end
    axi_rsp.b_valid  = (b_q.size() > 0) && (b_q[0].due <= cyc);
    axi_rsp.b        = '0;
    if (axi_rsp.b_valid) axi_rsp.b.resp = b_q[0].resp;
  end

  always @(posedge clk) if (rst_n) begin
    if (axi_req.ar_valid && axi_rsp.ar_ready) begin
      rsp_ent_t e;
      n_ar++;
      if (axi_req.ar.len != 0 || axi_req.ar.burst != axi_pkg::BURST_FIXED || axi_req.ar.size != 3'd2) n_bad_ax++;
      e.due = cyc + cfg_lat; e.data = smem_read(axi_req.ar.addr); e.resp = cfg_resp;
      r_q.push_back(e);
    end
    if (axi_req.aw_valid && axi_rsp.aw_ready) begin
      n_aw++;
      if (axi_req.aw.len != 0 || axi_req.aw.burst != axi_pkg::BURST_FIXED || axi_req.aw.size != 3'd2) n_bad_ax++;
      aw_pend.push_back(axi_req.aw.addr);
    end
    if (axi_req.w_valid && axi_rsp.w_ready) begin
      n_w++;
      if (!axi_req.w.last) n_bad_ax++;
      w_pend_d.push_back(axi_req.w.data); w_pend_s.push_back(axi_req.w.strb);
    end
    // AW va W co the den o chu ky khac nhau; ghi khi da co ca hai
    while (aw_pend.size() > 0 && w_pend_d.size() > 0) begin
      rsp_ent_t e;
      automatic addr_t a = aw_pend.pop_front();
      automatic data_t d = w_pend_d.pop_front();
      automatic strb_t s = w_pend_s.pop_front();
      for (int b = 0; b < 4; b++) if (s[b]) smem[{a[31:2], 2'b00} + b] = d[b*8 +: 8];
      e.due = cyc + cfg_lat; e.data = '0; e.resp = cfg_resp;
      b_q.push_back(e);
    end
    if (axi_rsp.r_valid && axi_req.r_ready) void'(r_q.pop_front());
    if (axi_rsp.b_valid && axi_req.b_ready) void'(b_q.pop_front());
  end

  // ---------------------------------------------------------------------------
  // Master TCDM: hang doi yeu cau, giu req cho toi khi gnt; phan hoi theo thu tu
  typedef struct { bit we; addr_t addr; data_t wdata; strb_t be; string tag; } mreq_t;
  typedef struct { bit we; addr_t addr; data_t exp; bit exp_err; int unsigned c_req, c_gnt; string tag; } outst_t;
  mreq_t   mq[$];
  outst_t  oq[$];
  data_t   ref_mem [addr_t];
  int unsigned n_req = 0, n_rsp = 0, n_mismatch = 0;
  bit exp_err_next = 0;
  int unsigned c_req_first = 0;
  bit req_pending = 0;

  task automatic check(bit c, string msg);
    if (!c) begin n_mismatch++; $display("MISMATCH cyc=%0d: %s", cyc, msg); end
  endtask

  function automatic data_t ref_read(addr_t a);
    addr_t wa = {a[31:2], 2'b00};
    if (ref_mem.exists(wa)) return ref_mem[wa];
    return smem_read(wa);   // chua ghi: slave tra mau mac dinh
  endfunction

  // Dieu khien req tai canh xuong
  always @(negedge clk) begin
    if (rst_n) begin
      if (!req_pending && mq.size() > 0) begin
        mem_req = 1'b1; mem_we = mq[0].we; mem_addr = mq[0].addr;
        mem_wdata = mq[0].wdata; mem_be = mq[0].be;
        req_pending = 1'b1; c_req_first = cyc;
      end else if (!req_pending) begin
        mem_req = 1'b0;
      end
    end
  end

  // Lay mau tai canh len
  int unsigned last_lat = 0, last_c_req = 0, last_c_gnt = 0, last_c_rsp = 0;
  bit          last_err;
  data_t       last_rdata;
  always @(posedge clk) if (rst_n) begin
    if (mem_req && mem_gnt) begin
      outst_t o;
      automatic mreq_t  m = mq.pop_front();
      o.we = m.we; o.addr = m.addr; o.c_req = c_req_first; o.c_gnt = cyc; o.tag = m.tag;
      o.exp = m.we ? '0 : ref_read(m.addr);
      o.exp_err = (cfg_resp != axi_pkg::RESP_OKAY);
      if (m.we && cfg_resp == axi_pkg::RESP_OKAY) begin
        automatic data_t old = ref_read(m.addr);
        for (int b = 0; b < 4; b++) if (m.be[b]) old[b*8 +: 8] = m.wdata[b*8 +: 8];
        ref_mem[{m.addr[31:2], 2'b00}] = old;
      end
      oq.push_back(o);
      n_req++;
      req_pending = 1'b0;
    end
    if (mem_rsp_valid) begin
      outst_t o;
      if (oq.size() == 0) begin
        check(0, "rvalid khong co yeu cau dang cho");
      end else begin
        o = oq.pop_front();
        n_rsp++;
        last_c_req = o.c_req; last_c_gnt = o.c_gnt; last_c_rsp = cyc;
        last_lat = cyc - o.c_req; last_err = mem_rsp_error; last_rdata = mem_rsp_rdata;
        if (o.tag != "")
          $display("REQ %-26s %s addr=%08h  req@%0d gnt@%0d rvalid@%0d  req->rvalid=%0d  err=%0d rdata=%08h",
            o.tag, o.we ? "W" : "R", o.addr, o.c_req, o.c_gnt, cyc, cyc - o.c_req, mem_rsp_error, mem_rsp_rdata);
        check(mem_rsp_error == o.exp_err, $sformatf("%s: err=%0d ky vong %0d", o.tag, mem_rsp_error, o.exp_err));
        if (!o.we && !o.exp_err)
          check(mem_rsp_rdata === o.exp, $sformatf("%s: rdata=%08h ky vong %08h", o.tag, mem_rsp_rdata, o.exp));
      end
    end
  end

  // So yeu cau dang cho tren AXI (da gnt, chua rvalid)
  int unsigned max_outst = 0;
  always @(posedge clk) if (oq.size() > max_outst) max_outst = oq.size();

  task automatic push_req(bit we, addr_t a, data_t d, strb_t be, string tag);
    mreq_t m; m.we = we; m.addr = a; m.wdata = d; m.be = be; m.tag = tag;
    mq.push_back(m);
  endtask
  task automatic wait_idle();
    while (mq.size() > 0 || oq.size() > 0 || req_pending) @(posedge clk);
    repeat (2) @(posedge clk);
  endtask

  // CSV
  int csv_fd = 0;
  bit csv_on = 1'b0;
  always @(posedge clk) if (csv_on && csv_fd != 0)
    $fdisplay(csv_fd, "%0d,%0d,%0d,%08h,%08h,%01h,%0d,%0d,%08h,%0d,%0d,%0d,%08h,%0d,%0d,%0d,%0d,%0d,%0d,%08h,%0d,%0d,%0d,%08h,%0d,%0d,%0d,%0d,%0d",
      cyc, mem_req, mem_we, mem_addr, mem_wdata, mem_be, mem_gnt, mem_rsp_valid, mem_rsp_rdata, mem_rsp_error,
      axi_req.aw_valid, axi_rsp.aw_ready, axi_req.aw.addr, axi_req.aw.len, axi_req.aw.burst,
      axi_req.w_valid, axi_rsp.w_ready, axi_req.w.last,
      axi_req.ar_valid, axi_req.ar.addr, axi_req.ar.len, axi_req.ar.burst, axi_rsp.ar_ready,
      axi_rsp.r.data, axi_rsp.r_valid, axi_req.r_ready, axi_rsp.b_valid, axi_req.b_ready, oq.size());

  // ---------------------------------------------------------------------------
  string vcd_file, csv_file;
  int unsigned seed;
  initial begin
    axi_rsp = '0;
    if (!$value$plusargs("SEED=%d", seed)) seed = 1;
    void'($urandom(seed));
    if ($value$plusargs("VCD=%s", vcd_file)) begin $dumpfile(vcd_file); $dumpvars(1, tb_axi_from_mem); end
    if ($value$plusargs("CSV=%s", csv_file)) begin
      csv_fd = $fopen(csv_file, "w");
      $fdisplay(csv_fd, "cycle,mem_req,mem_we,mem_addr,mem_wdata,mem_be,mem_gnt,mem_rsp_valid,mem_rsp_rdata,mem_rsp_error,aw_valid,aw_ready,aw_addr,aw_len,aw_burst,w_valid,w_ready,w_last,ar_valid,ar_addr,ar_len,ar_burst,ar_ready,r_data,r_valid,r_ready,b_valid,b_ready,outstanding");
    end
    $display("CONFIG axi_from_mem MaxRequests=%0d DataWidth=32 IdWidth=%0d SEED=%0d", MaxRequests, IW, seed);
    repeat (5) @(posedge clk);
    @(negedge clk) rst_n = 1'b1;
    repeat (2) @(posedge clk);

    csv_on = 1'b1;
    // D1/D2: doc va ghi don, slave ready = 1, phan hoi sau 1 chu ky
    cfg_lat = 1;
    push_req(0, 32'h1C00_0100, '0, 4'hF, "D1 read lat1");             wait_idle();
    push_req(1, 32'h1C00_0104, 32'hCAFE_0001, 4'hF, "D2 write lat1"); wait_idle();
    push_req(0, 32'h1C00_0104, '0, 4'hF, "D2b read back");            wait_idle();
    // D3: AR_READY = 0 trong 2 chu ky -> gnt tre
    @(negedge clk) cfg_ar_ready = 0;
    push_req(0, 32'h1C00_0108, '0, 4'hF, "D3 read ar_ready=0 x2");
    repeat (2) @(posedge clk);
    @(negedge clk) cfg_ar_ready = 1;
    wait_idle();
    // D4: W_READY = 0 mot chu ky: AW di truoc, W di sau (aw_sent_q)
    @(negedge clk) cfg_w_ready = 0;
    push_req(1, 32'h1C00_010C, 32'h0000_BEEF, 4'b0011, "D4 write w_ready=0 x1");
    @(posedge clk);
    @(negedge clk) cfg_w_ready = 1;
    wait_idle();
    // D5: 3 doc lien tiep, slave tre 4 chu ky -> toi da MaxRequests = 2 dang cho
    cfg_lat = 4;
    push_req(0, 32'h1C00_0200, '0, 4'hF, "D5 read#1 lat4");
    push_req(0, 32'h1C00_0204, '0, 4'hF, "D5 read#2 lat4");
    push_req(0, 32'h1C00_0208, '0, 4'hF, "D5 read#3 lat4");
    wait_idle();
    cfg_lat = 1;
    // D6: loi tu slave
    cfg_resp = axi_pkg::RESP_SLVERR;
    push_req(0, 32'h1A10_0000, '0, 4'hF, "D6 read SLVERR");     wait_idle();
    cfg_resp = axi_pkg::RESP_DECERR;
    push_req(1, 32'h1A10_0004, 32'h1, 4'hF, "D6 write DECERR"); wait_idle();
    cfg_resp = axi_pkg::RESP_OKAY;
    csv_on = 1'b0;
    $dumpoff;

    // Quet ngau nhien: 400 yeu cau, ready va do tre ngau nhien
    fork
      begin
        for (int k = 0; k < 400; k++)
          push_req(1'($urandom_range(0, 1)), 32'h1C01_0000 + 4 * $urandom_range(0, 15), $urandom, 4'($urandom_range(1, 15)), "");
      end
      begin
        repeat (1500) begin
          @(negedge clk);
          cfg_ar_ready = ($urandom_range(0, 3) != 0);
          cfg_aw_ready = ($urandom_range(0, 3) != 0);
          cfg_w_ready  = ($urandom_range(0, 3) != 0);
          cfg_lat      = $urandom_range(1, 6);
        end
        cfg_ar_ready = 1; cfg_aw_ready = 1; cfg_w_ready = 1;
      end
    join
    wait_idle();

    check(n_ar + n_aw == n_req, $sformatf("so giao dich AXI %0d (AR %0d + AW %0d) != so yeu cau mem %0d", n_ar + n_aw, n_ar, n_aw, n_req));
    check(n_aw == n_w, $sformatf("AW %0d != W %0d", n_aw, n_w));
    check(n_bad_ax == 0, $sformatf("%0d giao dich AXI khong phai len=0/FIXED/size=2/last=1", n_bad_ax));
    check(max_outst <= MaxRequests, $sformatf("toi da %0d yeu cau dang cho > MaxRequests", max_outst));
    check(n_rsp == n_req, $sformatf("rvalid %0d != gnt %0d", n_rsp, n_req));
    if (csv_fd != 0) $fclose(csv_fd);
    $display("SUMMARY mem_requests=%0d axi_ar=%0d axi_aw=%0d axi_w=%0d non_single_beat=%0d max_outstanding=%0d responses=%0d mismatches=%0d",
      n_req, n_ar, n_aw, n_w, n_bad_ax, max_outst, n_rsp, n_mismatch);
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
