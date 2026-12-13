# 第 1 周 RTL 自学教材：FIFO、CDC 与基础模块

  

## 0\. 怎么用这本教材

第 6 章给出 `pConst/basic_verilog` 的实现对照，读完本文件即可理解差异，不需要打开链接。

| 天 | 学习内容 | 动手任务 | 学完能做到 |
| --- | --- | --- | --- |
| 1 | 时钟采样、FIFO 指针与绕回 | 手推深度 4 的 FIFO | 解释地址相同为何既可能空也可能满 |
| 2 | Gray 编码、异步 FIFO | 手推判满；运行实验 A | 解释为什么翻转最高两位、为什么空满标志有延迟 |
| 3 | 亚稳态、两级同步 | 手推两级寄存器；运行实验 B 前半段 | 区分“采到了但不稳定”和“根本没采到” |
| 4 | 脉冲、握手和多位数据 | 运行实验 B 后半段 | 按信号语义和吞吐选择 CDC 方案 |
| 5 | `edge_detect`、`bin2gray`、`gray2bin`、`clk_divider` | 运行实验 C；完成结业题 | 能解释模块的输入契约、输出时序和边界 |

### 先读懂三个语法点

- `always_ff @(posedge clk)`：每个上升沿采样一次。`q <= d` 在该边沿读取 `d`，在非阻塞赋值更新阶段才改变 `q`。同一个边沿里的 `s1 <= d; s2 <= s1;` 意味着 `s2` 读的是**旧** `s1`，不是刚写进去的 `d`。
- `assign` 表示组合关系。`a ^ b` 是逐位异或，`>> 1` 右移一位并从高位补零，`{a,b}` 把两段拼起来。`3'b101` 是宽度为 3 的二进制数。
- `if (!rst_n)` 写在只有 `posedge clk` 的过程里是低有效**同步**复位；若敏感列表还有 `negedge rst_n`，则可以异步拉低复位。复位释放的时序是单独的设计问题，不要把“异步复位”理解为“任意时刻释放都安全”。

## 1\. 第 1 天：为什么 FIFO 需要绕回位？

FIFO（First In, First Out）保证先写进去的数据先读出来。把它想成四个循环使用的格子。`wbin` 指向**下次写入的位置**，`rbin` 指向**下次读取的位置**。低两位是地址，高一位记录地址绕回的奇偶。只有操作被接受时才推进指针。

| 操作后 | `wbin` | `rbin` | 数据量 | 状态 |
| --- | --- | --- | --- | --- |
| 复位 | `000` | `000` | 0 | 空 |
| 写入 A | `001` | `000` | 1 | 非空非满 |
| 再写 B、C、D | `100` | `000` | 4 | 满 |
| 试图再写 X | `100` | `000` | 4 | 写入被拒绝 |
| 读出 A | `100` | `001` | 3 | 非空非满 |
| 写入 E | `101` | `001` | 4 | 满，E 使用已释放的地址 0 |
| 依次读 B、C、D、E | `101` | `101` | 0 | 空 |

如果只看地址，复位时和写满时都是 `00 == 00`。加入绕回位后，完整指针相同表示空；地址相同但绕回位相反表示满。这个结论依赖于**禁止溢写和空读**。深度为 `2^A` 时，用 `A+1` 位指针，理论占用量为 `(wbin - rbin) mod 2^(A+1)`，合法范围为 `0..2^A`。例如 `wbin=001`、`rbin=111` 时，`(1-7) mod 8=2`，不是负数。

**纸笔练习：** 从 `wbin=101, rbin=001` 开始，先读两次，再写一次。写出每一步的指针、地址和占用量。答案在第 7 章。

## 2\. 第 2 天：Gray 指针如何跨域？

### 2.1 二进制寻址，Gray 编码传输

写域和读域各用自己的时钟。若直接把二进制指针 `011 → 100` 送到对侧，三位几乎同时改变，但布线延迟不同；接收端可能采到不属于这次转换任一端的值。逐位打两拍也不能把这些位重新拼成同一时刻的快照。

反射 Gray 码定义为 `g = b ^ (b >> 1)`。连续递增时，相邻状态只变一位，回绕也一样。

| 十进制 | 二进制 `b` | Gray `g` |
| --- | --- | --- |
| 0 | `000` | `000` |
| 1 | `001` | `001` |
| 2 | `010` | `011` |
| 3 | `011` | `010` |
| 4 | `100` | `110` |
| 5 | `101` | `111` |
| 6 | `110` | `101` |
| 7 | `111` | `100` |

例：`101 ^ 010 = 111`。反过来，最高位 `b[2]=g[2]`；其余位 `b[i]=b[i+1]^g[i]`。所以 `111` 解码时依次得到 `1`、`1^1=0`、`0^1=1`，结果为 `101`。

Gray 不是同步器。应在源域寄存 Gray 指针，再送到对侧两级同步器；物理实现还要约束 Gray 总线的位间偏斜或路径延迟，避免不同次转换在接收端重叠。目的域可以跳过中间指针值，因为它要的是对侧进度的安全估计，不是逐个接收指针事件。**不要把任意跳变的多位数据编码成 Gray 后就当成安全 CDC。**

### 2.2 为什么满时翻转 Gray 的最高两位？

深度 4 时，满意味着二进制写指针比读指针领先 4。模 8 加 4 只翻转 `b[2]`。但 `g[2]=b[2]`，`g[1]=b[2]^b[1]`，`g[0]=b[1]^b[0]`，所以 Gray 的 `g[2]`、`g[1]` 都翻转，`g[0]` 不变。例：读指针 `001` 的 Gray 为 `001`，满时写指针 `101` 的 Gray 为 `111`，不是 `101`。

写域用**本次操作后的写 Gray 指针**和**同步过来的读 Gray 指针**判满；读域用**本次操作后的读 Gray 指针**和**同步过来的写 Gray 指针**判空。这样接受最后一个写入的那个边沿之后就能拉高 `full`；读完最后一项后就能拉高 `empty`。标志分别属于写域、读域，不是两边共享的即时全局状态。对侧已经读走一项时，写域仍可能暂时报满；对侧刚写入时，读域仍可能暂时报空。这种保守延迟避免使用尚未确认的空间或数据。

### 实验 A：深度 4 的异步 FIFO

把整个代码块保存为 `lab_a.sv`。它包含设计和 testbench。先预测写入 `11 22 33 44` 后再写 `99` 的结果，以及读出 `11` 后写入 `55` 的位置。读口是**寄存输出**：只有读被接受，`rdata` 才在该读边沿后更新，不是预读接口。

```systemverilog
`timescale 1ns/1ps
module fifo4_demo (
    input logic wclk, rclk, wrst_n, rrst_n,
    input logic we, re,
    input logic [7:0] wdata,
    output logic [7:0] rdata,
    output logic full, empty
);
    logic [7:0] mem [0:3];
    logic [2:0] wb, rb, wg, rg;
    logic [2:0] wb_next, rb_next, wg_next, rg_next;
    (* ASYNC_REG = "TRUE" *) logic [2:0] rg_w1, rg_w2, wg_r1, wg_r2;
    wire w_take = we && !full;
    wire r_take = re && !empty;
    assign wb_next = wb + {2'b00, w_take};
    assign rb_next = rb + {2'b00, r_take};
    assign wg_next = wb_next ^ (wb_next >> 1);
    assign rg_next = rb_next ^ (rb_next >> 1);

    always_ff @(posedge wclk) begin
        if (!wrst_n) begin
            wb <= 0; wg <= 0; full <= 0;
            rg_w1 <= 0; rg_w2 <= 0;
        end else begin
            rg_w1 <= rg; rg_w2 <= rg_w1;
            wb <= wb_next; wg <= wg_next;
            full <= (wg_next == (rg_w2 ^ 3'b110));
            if (w_take) mem[wb[1:0]] <= wdata;
        end
    end
    always_ff @(posedge rclk) begin
        if (!rrst_n) begin
            rb <= 0; rg <= 0; empty <= 1; rdata <= 0;
            wg_r1 <= 0; wg_r2 <= 0;
        end else begin
            wg_r1 <= wg; wg_r2 <= wg_r1;
            rb <= rb_next; rg <= rg_next;
            empty <= (rg_next == wg_r2);
            if (r_take) rdata <= mem[rb[1:0]];
        end
    end
endmodule

module tb_a;
    logic wclk=0, rclk=0, wrst_n=0, rrst_n=0, we=0, re=0;
    logic [7:0] wdata=0, rdata;
    logic full, empty;
    fifo4_demo dut(.*);
    always #5 wclk = ~wclk;
    always #7 rclk = ~rclk;

    task automatic put(input logic [7:0] value, input logic accept);
        logic [2:0] old_ptr;
        @(negedge wclk); wdata=value; we=1; old_ptr=dut.wb;
        if (full !== !accept) $fatal(1,"Unexpected full before write");
        @(posedge wclk); #1;
        if (dut.wb !== (old_ptr + {2'b00,accept})) $fatal(1,"Write pointer");
        @(negedge wclk); we=0;
    endtask

    task automatic get(input logic [7:0] expected, input logic accept);
        logic [2:0] old_ptr;
        @(negedge rclk); re=1; old_ptr=dut.rb;
        if (empty !== !accept) $fatal(1,"Unexpected empty before read");
        @(posedge rclk); #1;
        if (dut.rb !== (old_ptr + {2'b00,accept})) $fatal(1,"Read pointer");
        if (rdata !== expected) $fatal(1,"Read %h expected %h",rdata,expected);
        @(negedge rclk); re=0;
    endtask

    initial begin
        $dumpfile("lab_a.vcd"); $dumpvars(0,tb_a);
        #22; wrst_n=1; rrst_n=1;
        get(8'h00,0);
        put(8'h11,1); put(8'h22,1); put(8'h33,1); put(8'h44,1);
        put(8'h99,0);
        repeat (4) @(negedge rclk);
        get(8'h11,1);
        repeat (4) @(negedge wclk);
        put(8'h55,1);
        repeat (4) @(negedge rclk);
        get(8'h22,1); get(8'h33,1); get(8'h44,1); get(8'h55,1);
        get(8'h55,0);
        $display("PASS A: order, wrap, full write blocked, empty read blocked");
        $finish;
    end
    initial begin #2000; $fatal(1,"Timeout A"); end
endmodule
```

预期：依次读出 `11 22 33 44 55`；`99` 不写入；空读不推进指针，`rdata` 保持 `55`。看波形时先加 `wb/rb`、`full/empty`，再加 `rg_w1/rg_w2`、`wg_r1/wg_r2`，找出 `11` 被读走后写侧何时解除满。代码中的等待是为了让确定性测试容易读，不是生产接口必须等待的固定拍数。该模型只演示功能：工程实现还需验证双时钟 RAM 推断、目标平台 CDC 约束、复位策略、吞吐和边界。这里要求两个域在开始传输前都完成复位；不支持运行中任意单侧复位后继续传输。

## 3\. 第 3 天：两级同步到底解决什么？

触发器需要输入在采样边沿前后的一小段时间内稳定，分别称为建立时间和保持时间。异步信号若在这段窗口内改变，第一级触发器可能进入亚稳态，输出需要额外时间才稳定。第二级在下一个接收时钟边沿才采样，给第一级留出解析时间，**降低亚稳态传播概率，但不能消除它**。第一拍只应供后续同步级使用，不应同时驱动普通业务逻辑。同步器的实现属性和布线也会影响可用解析时间。

理想仿真中，假设 `d` 在接收边沿 E1 之前已稳定变成 1：

| 接收边沿后 | `d` | `s1` | `s2` |
| --- | --- | --- | --- |
| E0 | 0 | 0 | 0 |
| E1 | 1 | 1 | 0 |
| E2 | 1 | 1 | 1 |

如果脉冲在两个接收边沿之间从 0 变 1 又回 0，`s1` 根本没见过 1，`s2` 也不可能恢复它。这是**漏采**，即使没有亚稳态也会发生。普通 RTL 仿真能演示漏采和流水延迟，不能用来证明实际亚稳态概率或 MTBF。

## 4\. 第 4 天：电平、事件和数据要用不同协议

| 需要传什么 | 建议方案 | 必须满足的条件 |
| --- | --- | --- |
| 稳定的单比特状态，例如模式位 | 目的域两级同步 | 电平保持足够久，且不要求保留每次跳变 |
| 稀疏短事件，例如一次通知 | toggle 同步后做边沿检测 | 事件间隔足以让目的域分辨每次翻转；复位初态一致 |
| 每个事件都不能丢，且可反压 | 请求/应答握手 | 源端等待 `ready` 或应答；忙时新事件需等待或缓冲 |
| 偶发多位字，例如配置值 | 源域锁存数据 + 同步请求/应答 | 数据在请求前后按协议稳定，目的端采样时已到齐；返回应答后才可覆盖 |
| 连续多位流，例如采样数据 | 异步 FIFO | 生产端遵守 `full`，消费端遵守 `empty`；容量匹配突发和速率差 |

### 4.1 Toggle 不是事件队列

源域每接收一个事件就把一位状态翻转。目的域先打两拍，再将第二拍与它的上一拍做异或。短脉冲虽然结束了，翻转后的状态仍保持，因此目的域有机会看到。但两次翻转如果都发生在目的域两次有效采样之间，`0 → 1 → 0` 会看起来像从未变化。若源端可能突发，不要靠经验猜一个最小间隔；用握手或 FIFO，或者证明在最坏时钟比和相位下也能满足协议。

### 4.2 多位数据握手：先固定数据，再通知对方

以传输 `8'hA5` 为例：① 源域把数据锁进 `hold_data` 并发出请求；② 请求经同步到目的域，目的域在确认数据路径已满足稳定窗口后锁存 `hold_data`；③ 目的域发回应答；④ 应答经同步返回，源域才可覆盖 `hold_data`。一种实现是 `req`/`ack` 各用一位 toggle：源端 `req == ack_sync` 时空闲，目的端 `req_sync != ack` 时有待接收数据，成功接收后令 `ack` 跟上 `req_sync`。如果目的端没准备好，不应提前应答。实现时要为数据路径与控制路径的相对延迟设定约束，并定义复位和在途事务的处理方式。

为什么不能把 `8'h7F → 8'h80` 的每一位分别打两拍？因为八位都变化，位间可能在不同目的时钟拍被接受，拼出来的字可能既不是旧字也不是新字。**同步一个请求，和同步一个数据字，是两个不同的问题。**

### 实验 B：用同一输入比较直接同步和 toggle

把代码保存为 `lab_b.sv`。源时钟周期 6 ns，目的时钟周期 20 ns。第一段脉冲在 36–42 ns，覆盖源边沿 39 ns，但避开目的边沿 30 和 50 ns。第二段在 92–98 ns 和 104–108 ns 各送一次，覆盖源边沿 93 和 105 ns，两个事件都在目的边沿 90 和 110 ns 之间。先预测两条路径各看到几次事件，再运行。

```systemverilog
`timescale 1ns/1ps
module cdc_demo (
    input logic src_clk, dst_clk, rst_n, src_pulse,
    output logic level_out, event_out
);
    logic source_toggle, previous_toggle;
    (* ASYNC_REG = "TRUE" *) logic level_s1, level_s2, toggle_s1, toggle_s2;
    always_ff @(posedge src_clk) begin
        if (!rst_n) source_toggle <= 0;
        else if (src_pulse) source_toggle <= ~source_toggle;
    end
    always_ff @(posedge dst_clk) begin
        if (!rst_n) begin
            level_s1 <= 0; level_s2 <= 0;
            toggle_s1 <= 0; toggle_s2 <= 0; previous_toggle <= 0;
        end else begin
            level_s1 <= src_pulse; level_s2 <= level_s1;
            toggle_s1 <= source_toggle; toggle_s2 <= toggle_s1;
            previous_toggle <= toggle_s2;
        end
    end
    assign level_out = level_s2;
    assign event_out = toggle_s2 ^ previous_toggle;
endmodule

module tb_b;
    logic src_clk=0, dst_clk=0, rst_n=0, src_pulse=0;
    logic level_out, event_out;
    int level_high_cycles=0, events=0;
    cdc_demo dut(.*);
    always #3 src_clk = ~src_clk;
    always #10 dst_clk = ~dst_clk;
    always @(posedge dst_clk) begin
        if (rst_n && level_out) level_high_cycles++;
        if (rst_n && event_out) events++;
    end
    initial begin
        $dumpfile("lab_b.vcd"); $dumpvars(0,tb_b);
        #25 rst_n=1;
        #11 src_pulse=1; #6 src_pulse=0;
        #49;
        if (level_high_cycles!=0 || events!=1) $fatal(1,"Sparse event");
        $display("PASS B1: direct=0, toggle=1");
        #1 src_pulse=1; #6 src_pulse=0;
        #6 src_pulse=1; #4 src_pulse=0;
        #63;
        if (level_high_cycles!=0 || events!=1) $fatal(1,"Fast pair");
        $display("PASS B2: fast pair adds no events to either path");
        $finish;
    end
endmodule
```

预期：50 ns 后 `toggle_s1` 变 1，70 ns 后 `toggle_s2` 变 1，`event_out` 在 70–90 ns 为高，接收逻辑在 90 ns 边沿消费一次。快速双事件让 `source_toggle` 在 93 ns 和 105 ns 翻转，110 ns 采到的仍是先前状态。**本实验的 `src_pulse` 约定只在一个源边沿为高；如果保持多拍，此实现会每拍翻转。** 想把长高电平视为一个事件，先在源域做上升沿检测。

## 5\. 第 5 天：读懂四个常用模块

### 5.1 `edge_detect`：当前值与历史值的比较

令 `prev` 保存上一次采样值。`rise = sig & ~prev`，`fall = ~sig & prev`，`both = sig ^ prev`。组合版会随当前输入改变，脉宽不一定恰好一拍；寄存版把比较结果在时钟边沿采样后输出。**边沿检测不等于同步**，异步输入要先用合适的 CDC 方案。复位把历史清零后，如果输入一开始就是高，首次采样可能被解释为上升沿；如果业务不允许，要先建立基线或屏蔽启动期。

### 5.2 `bin2gray` 与 `gray2bin`：编码和解码是纯组合逻辑

二进制转 Gray 是右移异或；Gray 转二进制是从最高位往下做前缀异或。两者都不需要时钟或复位。检验时不要只测往返，还要测**已知 Gray 序列**，否则一对互逆但都写错的函数也可能通过往返测试。

### 5.3 `clk_divider`：计数位是方波，clock enable 是单拍使能

三位计数器在 `ena=1` 时循环 `000,001,010,011,100,101,110,111`。最低位每拍翻转，完整周期是两个输入周期；第 `k` 位频率为 `f_clk / 2^(k+1)`，从 `k=0` 开始。`ena=0` 时计数保持，不能再把输出当成固定频率时钟。若只希望逻辑每 8 拍执行一次，通常保持原 `clk`，用 `tick = ena && (count == 7)` 作为使能，在计数回零的边沿执行。若确实要产生并分发新时钟，要考虑专用时钟资源、生成时钟约束和跨域关系。

### 实验 C：四个模块的最小实现和自检

把代码保存为 `lab_c.sv`。先预测 `sig` 的采样序列 `0,1,1,0` 对应的边沿输出，以及计数器从 7 回到 0 时 `tick` 在哪个边沿被消费。

```systemverilog
`timescale 1ns/1ps
module edge_demo(input logic clk, rst_n, sig, output logic rise, fall, both);
    logic prev;
    always_ff @(posedge clk) begin
        if (!rst_n) begin prev<=0; rise<=0; fall<=0; both<=0; end
        else begin
            rise <= sig & ~prev;
            fall <= ~sig & prev;
            both <= sig ^ prev;
            prev <= sig;
        end
    end
endmodule

module bin2gray_demo #(parameter integer W=3)
    (input logic [W-1:0] b, output logic [W-1:0] g);
    assign g = b ^ (b >> 1);
endmodule

module gray2bin_demo #(parameter integer W=3)
    (input logic [W-1:0] g, output logic [W-1:0] b);
    always @* begin
        b[W-1] = g[W-1];
        for (integer i=W-2; i>=0; i=i-1) b[i] = b[i+1] ^ g[i];
    end
endmodule

module divider_demo(input logic clk, rst_n, ena,
                    output logic [2:0] count, output logic tick);
    assign tick = rst_n && ena && (count==3'd7);
    always_ff @(posedge clk) begin
        if (!rst_n) count <= 0;
        else if (ena) count <= count + 3'd1;
    end
endmodule

module tb_c;
    logic clk=0, rst_n=0, sig=0, ena=0;
    logic rise, fall, both, tick;
    logic [2:0] b=0, g, decoded, count;
    logic [2:0] expected [0:7];
    int ticks=0;
    always #5 clk=~clk;
    edge_demo e(clk,rst_n,sig,rise,fall,both);
    bin2gray_demo enc(b,g);
    gray2bin_demo dec(g,decoded);
    divider_demo div(clk,rst_n,ena,count,tick);
    always @(posedge clk) if (tick) ticks++;

    task automatic edge_case(input logic value, er, ef);
        @(negedge clk); sig=value;
        @(posedge clk); #1;
        if ({rise,fall,both} !== {er,ef,(er|ef)}) $fatal(1,"Edge case");
    endtask

    initial begin
        $dumpfile("lab_c.vcd"); $dumpvars(0,tb_c);
        expected[0]=0; expected[1]=1; expected[2]=3; expected[3]=2;
        expected[4]=6; expected[5]=7; expected[6]=5; expected[7]=4;
        for (int i=0; i<8; i++) begin
            b=i[2:0]; #1;
            if (g !== expected[i] || decoded !== b) $fatal(1,"Gray index %0d",i);
        end
        @(negedge clk); rst_n=1;
        edge_case(0,0,0); edge_case(1,1,0);
        edge_case(1,0,0); edge_case(0,0,1);
        @(negedge clk); ena=1;
        for (int j=1; j<=10; j++) begin
            @(posedge clk); #1;
            if (count !== j[2:0]) $fatal(1,"Count step %0d",j);
        end
        @(negedge clk); ena=0;
        repeat (3) @(posedge clk);
        #1;
        if (count !== 3'd2 || ticks != 1) $fatal(1,"Enable/tick");
        $display("PASS C: Gray table, round trip, edges, divider and enable");
        $finish;
    end
endmodule
```

预期：边沿输出 `(rise,fall,both)` 依次是 `000,101,000,011`。计数器第 7 次使能边沿后变为 7，`tick` 随即为高；第 8 次使能边沿消费它，计数回零后 `tick` 变低。10 个使能边沿后 `count=2`，关闭 `ena` 后保持 2。

## 6\. 与 `pConst/basic_verilog` 的源码对照（可离线阅读）

下表是对仓库实现的摘要；上面的代码用来学习原理，接口和时序不保证与仓库兼容。

| 仓库模块 | 实现要点 | 读代码时应注意 |
| --- | --- | --- |
| `cdc_data.sv` \[1\]、`delay.sv` \[2\] | `cdc_data` 是单比特封装，实例化两级、单比特的 `delay`，常使能，不额外注册输出 | 把它阵列化只得到多条单比特同步链，不会自动保证任意数据总线一致 |
| `cdc_strobe.sv` \[3\] | 源域检测上升沿，推进两位 Gray 状态；目的域比较连续两级采样是否不同来产生 strobe | 不是实验 B 的单比特 toggle，也不是按差值恢复事件数量的计数器。若跳过多个状态，只能报告“不同”一次；整圈后可能完全看不出变化。源码比较包含首个接收采样级，且复位分支会用源状态对齐接收寄存器。不要把它当作通用、已验证的 CDC 模板；实际复用应审查同步级、复位和时序约束 |
| `edge_detect.sv` \[4\] | 保存上一拍输入，逐位生成上升、下降和双边沿；参数选择组合或寄存输出，带低有效异步复位 | 实验 C 只演示单比特寄存版，且用同步复位。组合版不能假定脉冲恰好一拍 |
| `bin2gray.sv` \[5\] | 组合逻辑，用二进制输入与其右移值异或 | 源码说明文字的转换方向与端口和实现不一致，以 `bin_in → gray_out` 为准 |
| `gray2bin.sv` \[6\] | 组合逻辑，将 Gray 输入的不同右移量累积异或；数学上等价于前缀异或 | 方向以 `gray_in → bin_out` 为准。实验 C 用递推形式实现同一数学关系 |
| `clk_divider.sv` \[7\] | 使能时递增，输出整个计数向量，低有效同步复位 | 实验 C 另外提供 `tick`，原模块不提供这个端口 |

## 7\. 自测题与答案

**先做题。** 1–4 题检验原理，5–8 题检验能否用到设计中。

1. 深度 4，初始 `wbin=101, rbin=001`。先读两次再写一次，每步占用量是多少？
2. 二进制 `110` 的 Gray 值是什么？Gray `101` 解码是多少？
3. 深度 4，读指针 Gray 为 `011`。满时写指针 Gray 应是什么？为什么？
4. 目的域边沿为 10、30、50 ns，异步脉冲在 13–19 ns 为高。两级同步器会看到它吗？
5. 为什么两次快速 toggle 会完全消失？两位 Gray 事件状态能保证无损吗？
6. 一个配置字每秒更新一次，目的端每个字都必须正确收到。用什么结构？什么时候可以覆盖旧字？
7. 输入时钟 80 MHz，连续使能时计数器 `count[2]` 频率多少？若只要每 8 拍运行一次逻辑，怎么做？
8. FIFO 写满后读域已经取走一项，但 `full` 仍为 1，是否一定是 bug？如何定位？

**参考答案**

1. 初始占用 4。第一次读用地址 `01`，`rbin=010`，占用 3；第二次读用地址 `10`，`rbin=011`，占用 2；写用地址 `01`，`wbin=110`，占用 3。
2. `110 ^ 011 = 101`。`101` 解码为 `110`。
3. `011 ^ 110 = 101`。`011` 对应二进制 2，领先深度 4 是 6，二进制 `110` 对应 Gray `101`。
4. 不会。目的域没有任何采样边沿落在高电平内。这不是亚稳态造成的。
5. 两次翻转回到原值，目的域如果没采到中间状态，就没有差异。两位 Gray 状态有四个状态，但只比较是否变化并不能恢复跳过的事件数量。
6. 源端锁存多位数据，跨域同步请求，目的端在满足数据稳定条件且可接收时锁存，随后返回应答。源端收到同步后的应答才可覆盖旧字。
7. `80/2^3 = 10 MHz`。用原时钟和每 8 拍一次的 `tick` 作为使能，不必用 `count[2]` 当新时钟。
8. 不一定。先确认 `rb/rg` 真的推进，再跟踪 `rg_w1 → rg_w2 → full`。若读指针已同步到写域且确实释放了空间，`full` 仍持续不解除，再查判满比较、复位和时钟。

### 结业练习：先选协议，再写代码

场景：快速域向慢速域传 8 位测量值，最多突发 4 项，慢速域可能暂停，不能丢样。写下：① 为什么不选两级同步或单比特 toggle；② 什么时候生产端可以提交；③ 什么时候消费端可以读取；④ 用哪四种测试证明边界正确。

**参考解法：** 选异步 FIFO，前提是生产端可在 `full` 时停住并保持待提交数据，或上游另有足够缓存。`!full` 时写侧才能接受，`!empty` 时读侧才能接受。至少测试满写拒绝、空读拒绝、绕回后顺序、读写时钟相位/速率变化下的并行传输。深度 4 可存 4 项，但只有开始时有 4 个空位且上游遵守反压，才可保证接收整个四项突发；如果消费者能无限暂停而生产者不能停，任何有限深度都不能保证永不丢失。

## 8\. 仿真操作卡与排错

已安装 Icarus Verilog 时，在保存 `.sv` 的目录运行下列命令。每次复制的是对应实验的**完整**代码块，不要把 Markdown 的反引号复制进去。也可在其他支持 SystemVerilog 的仿真器中选择对应的 `tb_a`、`tb_b`、`tb_c` 为顶层。

```sh
iverilog -g2012 -s tb_a -o lab_a.vvp lab_a.sv
vvp lab_a.vvp
iverilog -g2012 -s tb_b -o lab_b.vvp lab_b.sv
vvp lab_b.vvp
iverilog -g2012 -s tb_c -o lab_c.vvp lab_c.sv
vvp lab_c.vvp
```

- `-g2012` 选择 SystemVerilog 语言模式，`-s` 指定 testbench 顶层。没有波形查看器也能根据 `PASS` 或 `$fatal` 判断结果。VCD 是运行时生成的，不是额外输入文件。
- 找不到 `iverilog` 或 `vvp`：先确认仿真器已安装且命令在 PATH 中。若暂时没有仿真器，按正文的表格和时间点手推，仍可完成概念学习。
- 编译报 `Unknown module`：检查是否复制了整个代码块，且顶层名称与命令一致。
- 看见 `X`：先检查复位是否在相应时钟域被采样；实验 A 的 RAM 未清零，未写入地址可能是未知值，但空读不应更新输出。
- 检查值慢一拍：区分边沿前的旧值和非阻塞更新后的新值。实验 A/C 用 `#1` 在边沿后检查；实验 B 的接收计数器在边沿上消费边沿前已稳定的输出。
- `PASS` 仅代表给定功能场景符合预期，不代表 CDC、复位、RAM 映射和物理时序已通过工程签核。

### 学完后的自检

不看代码，用自己的话回答三个问题：**FIFO 为什么需要绕回位？两级同步为什么会漏掉短脉冲？多位数据为什么需要协议？** 能给出一个反例和一种合适的解决方案，比背出模块端口更重要。

### 参考出处（仅用于追溯，不是学习前置）

\[1\] [仓库 cdc_data.sv](https://github.com/pConst/basic_verilog/blob/master/cdc_data.sv)  
\[2\] [仓库 delay.sv](https://github.com/pConst/basic_verilog/blob/master/delay.sv)  
\[3\] [仓库 cdc_strobe.sv](https://github.com/pConst/basic_verilog/blob/master/cdc_strobe.sv)  
\[4\] [仓库 edge_detect.sv](https://github.com/pConst/basic_verilog/blob/master/edge_detect.sv)  
\[5\] [仓库 bin2gray.sv](https://github.com/pConst/basic_verilog/blob/master/bin2gray.sv)  
\[6\] [仓库 gray2bin.sv](https://github.com/pConst/basic_verilog/blob/master/gray2bin.sv)  
\[7\] [仓库 clk_divider.sv](https://github.com/pConst/basic_verilog/blob/master/clk_divider.sv)  
\[8\] [Icarus Verilog 文档](https://steveicarus.github.io/iverilog/)