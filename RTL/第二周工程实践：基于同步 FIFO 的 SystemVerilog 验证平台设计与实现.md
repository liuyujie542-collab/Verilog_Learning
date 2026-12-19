# 第二周工程实践：基于同步 FIFO 的 SystemVerilog 验证平台设计与实现

如何从外部判断每一拍的行为是否符合规格？当测试程序和电路同时响应时钟时，如何保证比较的是同一次传输？第 1～5 章建立基准测试，第 6～9 章引入接口、端口视图和时钟块，第 10～13 章完成分层测试与故障定位。附录 A、B 合在一起构成完整的 V8 示例。

## 第 1 章　从接口规格到验证计划

**学习目标**　根据接口规格独立判断每一拍接受了哪些操作，推导数据和状态标志的期望值，并将这些判断写成可检查的验证点。

### 1.1　四字节同步 FIFO 的接口约定

一台仪器每完成一次测量便提交一个字节。处理器按测量顺序取数，偶尔暂停。二者共用同一个时钟，中间用一个可容纳四个字节的先进先出存储器（FIFO）缓冲。假定缓冲区已经写满，恰好在下一拍处理器要读出一个字节，而仪器又送来了新数据。新数据能否进入缓冲区？两种实现都可能维持先进先出的顺序，却对这个请求作出不同处理。验证之前必须先确定接口约定。

本书采用表 1-1 的接口。所有方向均以被测设计（design under test，DUT）为参照。除特别注明外，数据字节均以十六进制表示，计数和时间采用十进制。

**表 1-1　同步 FIFO 的外部信号**

| 信号 | 方向与位宽 | 含义 |
|---|---|---|
| `clk` | 输入，1 位 | 上升沿采样 |
| `rst_n` | 输入，1 位 | 低有效同步复位，优先于读写 |
| `wr`、`rd` | 输入，各 1 位 | 本拍写请求、读请求 |
| `wdata` | 输入，8 位 | 写入被接受时采样的数据 |
| `rdata` | 输出，8 位 | 最近一次成功读取的字节，复位后为 00 |
| `full`、`empty` | 输出，各 1 位 | 当前有效字节数分别为 4、0 时置位 |

设上升沿前队列长度为 n。正常工作期间，该边沿接受写入和读取的条件分别为

```text
W = wr && (n < 4)
R = rd && (n > 0)
n_next = n + W − R
```

式中 W、R 取 0 或 1。两个条件都使用同一个旧长度。因此当 wr 和 rd 同时为 1 时，空队列只接受写，满队列只接受读，长度为 1～3 时读写均被接受。若同时接受，读出原队首，并把新数据加入队尾。读取成功后，读寄存器在该边沿后更新。读请求被拒绝或没有读请求时，读寄存器保持原值。

**例 1.1　满边界上的两次连续请求**

设队列从头到尾为 [11, 22, 33, 44]，随后连续两拍同时请求读写，写数据依次为 66、77。求两拍后的队列和读输出。

**解**　第一拍 n = 4，故 W = 0、R = 1。取走 11 后剩下 [22, 33, 44]。第二拍 n = 3，故 W = R = 1。取走 22，加入 77，得到 [33, 44, 77]。两拍的读输出依次为 11、22。若发送方需要保留 66，必须重新提交。本例第二拍提交了新的字节。

### 1.2　选择能够区分不同实现的输入

设错误电路在写满时大意地覆盖了队首。若五次写入均为 00，读出四个零仍符合预期。让五个字节互不相同，覆盖就会在第一次读取时显现。表 1-2 的每一行给出一种可被观察的差异。

**表 1-2　验证计划与观测依据**

| 编号 | 前提及输入 | 观测时刻与合格条件 |
|---|---|---|
| F1 | 复位在上升沿有效 | 更新后 empty 为 1、full 为 0、rdata 为 00 |
| F2 | 空时同时读写 11 | 更新后退出空状态，rdata 保持 00，后来首次读出 11 |
| F3 | 连写至满，紧接着再写 55 | 第四项写完即满，第五次请求后仍满，原队首保留 |
| F4 | 满时同时读写 66 | 读出 11 并解除满，后续读回序列中没有 66 |
| F5 | 尚有三项时同时读写 77 | 先读出 22，最终读到队尾的 77 |
| F6 | 取走最后一项后再读 | 第一次更新后置空，空读时输出保持 77 |

F4 和 F5 的区别需要结合后续读取才能完整判定。仅观察同拍的 rdata 可以确认读出的字节，至于写入的数据是否正确存入，则要等它到达队首才有直接证据。

**本章小结**　先确定采样前的状态，再推导接受条件与更新结果。验证点应同时规定激励、观测时刻和可判定的预期行为。

**习题 1.1**　初始仅有一个字节 A1，读输出为 00。先同时请求读写 B2，随后连续读两拍。列出三拍更新后的队列、rdata 和 empty。若第一拍只检查占用量，会漏掉什么错误？

## 第 2 章　用传统 Verilog 描述定向测试（V1）

**学习目标**　构造时钟、复位和连续请求，区分激励时刻、采样边沿与观察时刻，手工判读一条仿真记录。

### 2.1　时间轴与事件控制

测试平台（testbench）从外部驱动 DUT，观察其输出。传统 Verilog 中，过程内赋值的驱动变量可声明为 reg，与 DUT 输出相连的网络声明为 wire。测试平台中的 reg 可以由仿真程序在任意规定时刻改变。其声明本身并不要求实际电路中存在触发器。

**代码 2-1　时钟、复位与前两次请求的定向驱动示例**

```verilog
`timescale 1ns/1ps
module tb_v1;
    reg clk, rst_n, wr, rd;
    reg [7:0] wdata;
    wire [7:0] rdata;
    wire full, empty;
    fifo4 dut(clk, rst_n, wr, rd, wdata, rdata, full, empty);
    always #5 clk = ~clk;
    initial begin
        clk = 0; rst_n = 0; wr = 0; rd = 0; wdata = 0;
        @(negedge clk);
        rst_n = 1; wr = 1; rd = 1; wdata = 8'h11;
        @(negedge clk);
        wr = 1; rd = 0; wdata = 8'h22;
        @(negedge clk);
        wr = 0; rd = 0;
        #1; $finish;
    end
    always @(posedge clk) begin
        #1;
        $display("%0d ns full=%b empty=%b data=%h",
                 $time, full, empty, rdata);
    end
endmodule
```

时间单位为 1 ns，时间精度为 1 ps。clk 每 5 ns 翻转一次，周期为 10 ns。5 ns 上升沿采到复位有效。10 ns 下降沿释放复位并施加第一笔请求。15 ns 上升沿 DUT 采样，寄存器随后完成非阻塞赋值更新。观察过程在 16 ns 打印结果。两个过程并行执行，等待打印不会妨碍驱动过程继续运行。

### 2.2　十一笔请求的基准记录

**例 2.1　由输入恢复预期波形**

将代码 2-1 的两笔请求扩展为表 2-1 的十一笔请求。每行的输入在该上升沿之前 5 ns 已经建立。题目要求确定上升沿后 1 ns 的输出。表中“—”表示没有有效写数据，实际驱动为 00。复位行不计入十一笔请求。

**表 2-1　统一激励与手推结果。队首位于最左侧**

| 拍号 | 采样 / 观察（ns） | wr rd | wdata | 实际应接受 | 更新后队列 | rdata | full empty |
|---|---|---|---|---|---|---|---|
| 复位 | 5 / 6 | 00 | — | 复位 | 空 | 00 | 01 |
| 1 | 15 / 16 | 11 | 11 | 写 | 11 | 00 | 00 |
| 2 | 25 / 26 | 10 | 22 | 写 | 11 22 | 00 | 00 |
| 3 | 35 / 36 | 10 | 33 | 写 | 11 22 33 | 00 | 00 |
| 4 | 45 / 46 | 10 | 44 | 写 | 11 22 33 44 | 00 | 10 |
| 5 | 55 / 56 | 10 | 55 | 拒绝写 | 11 22 33 44 | 00 | 10 |
| 6 | 65 / 66 | 11 | 66 | 读 | 22 33 44 | 11 | 00 |
| 7 | 75 / 76 | 11 | 77 | 读和写 | 33 44 77 | 22 | 00 |
| 8 | 85 / 86 | 01 | — | 读 | 44 77 | 33 | 00 |
| 9 | 95 / 96 | 01 | — | 读 | 77 | 44 | 00 |
| 10 | 105 / 106 | 01 | — | 读 | 空 | 77 | 01 |
| 11 | 115 / 116 | 01 | — | 拒绝读 | 空 | 77 | 01 |

**解**　由复位行的空队列出发，逐行使用第 1 章的 W、R 即得表中结果。第 6、7 拍对应例 1.1。最后两行的输出完全相同，只有第 10 拍完成了读取。若仅从输出数值是否变化推断读取次数，两个相同的连续字节也可能被误计成一个字节。判断传输必须结合边沿前的请求和状态。

**本章小结**　V1 用明确时刻的赋值生成激励，借助人工推演判断输出。每笔请求占一个完整周期，尤其在写满后紧接着提出第五次写请求。

**习题 2.1**　表 2-1 中第 6 拍的读数据在 65 ns 边沿前、66 ns、76 ns 分别为何值？若在 DUT 更新前立即比较新数据，第一处读数据误报发生在哪一拍？

## 第 3 章　请求类型、函数与任务（V2）

**学习目标**　用类型描述请求的结构，区分构造请求所需的计算和施加请求所需的时钟等待。

### 3.1　用类型保留信息

V1 中的 wr、rd 与 wdata 共同描述一笔请求。若把三者作为一次通信的整体，便得到一条事务（transaction）。SystemVerilog 的 typedef 可以给类型命名。枚举类型 enum 用名字表示有限种操作，紧凑结构体 struct packed 使若干字段按声明顺序组成一个连续位向量。

**代码 3-1　请求类型与构造函数**

```systemverilog
typedef enum logic [1:0] {IDLE, READ, WRITE, BOTH} op_t;
typedef struct packed {
    op_t op;
    logic [7:0] data;
} req_t;

function automatic req_t make_req(input op_t op,
                                   input logic [7:0] data);
    req_t item;
    item.op = op;
    item.data = data;
    return item;
endfunction
```

枚举值默认从 0 依次增加。因此四个名字分别对应 00、01、10、11，恰与有序拼接 `{wr,rd}` 一致。op 占高两位，data 占低八位。这种对应关系依赖枚举编码。交换 READ 与 WRITE 的声明顺序会改变驱动结果。

logic 每位可表示 0、1、X 和 Z；X 表示未知，Z 表示高阻。二态类型 bit 的每一位只有 0 和 1。四态值赋给 bit 时，X 与 Z 都会转换为 0。若把实际读出的 `8'b0000_000x` 暂存到 bit 向量，检查器会看到确定的零。因此接口观测值应保留四态信息。

### 3.2　计算与时间控制

函数 function 在调用处返回结果，执行过程不消耗仿真时间。任务 task 允许等待边沿、延迟和其他时间事件。automatic 使每次调用拥有独立的形参和局部变量，重叠调用时仍须协调对公共接口的驱动。

**代码 3-2　单拍驱动任务及调用示例**

```systemverilog
task automatic step(input req_t req);
    @(negedge clk);
    rst_n = 1;
    {wr,rd} = req.op;
    wdata = req.data;
    @(posedge clk);
    #1;
endtask

// 复位检查后，在同一 initial 过程中依次调用
// step(make_req(BOTH,  8'h11));
// step(make_req(WRITE, 8'h22));
```

**例 3.1　一次调用占用多少时间？**

设复位检查在 6 ns 完成，此时执行代码 3-2 中的第一条调用。求请求的位模式、驱动时刻和任务返回时刻。

**解**　函数在 6 ns 返回 `10'b11_0001_0001`。任务在 10 ns 驱动输入，在 15 ns 等到采样沿，于 16 ns 返回。下一条调用在 20 ns 驱动输入，故两个采样沿相隔 10 ns。若任务末尾再增加一次等待下降沿，第一条调用将到 20 ns 才返回，下一条调用要等到 30 ns 才驱动新值。原来的请求可能在 25 ns 被重复采样。

**本章小结**　V2 将请求内容封装为值，将驱动时序封装为过程。判断重构是否改变行为，应逐拍核对接口波形，尤其要检查任务调用之间的间隔。

**习题 3.1**　依次调用 `make_req(WRITE,8'hA5)` 和 `make_req(READ,8'h00)`，求两个返回值的位模式。若两次均在 6 ns 计算完，再顺序调用两次 step，求两个采样时刻。

## 第 4 章　用队列建立参考模型（V3）

**学习目标**　依据数据的访问方式选择容器，并利用队列预测 FIFO 的输出。参考模型只依赖接口规格与输入历史。

### 4.1　数组与队列

硬件存储器由固定地址访问。验证平台还需要保存长度可变的激励序列、等待读回的数据和带标识符的请求。表 4-1 中四种容器的每个元素都是八位无符号四态数。声明中变量名前的范围给出单个元素的位宽，变量名后的维度给出元素的组织方式。

**表 4-1　按访问方式选择容器**

| 声明 | 组织方式 | 典型操作 |
|---|---|---|
| `logic [7:0] mem [0:3];` | 定长数组，四个地址 | `mem[2][7]` 取地址 2 的最高位 |
| `logic [7:0] seq_data[];` | 动态数组，运行时决定长度 | `seq_data = new[11];` 分配十一项 |
| `logic [7:0] q[$];` | 队列，按相对位置访问 | `q.push_back(x);` 从尾部加入 |
| `logic [7:0] pending[int unsigned];` | 关联数组，按无符号整数键检索 | `pending.exists(17)` 检查键 17 是否存在 |

动态数组初始长度为 0。若已有三项，执行 `seq_data = new[5](seq_data);` 将保留前三项，新增的两个四态元素初值为 X。省略括号中的旧数组将重新初始化全部元素。若以事务编号保存两个在途响应，分别写入 pending[17] 和 pending[900]，则 `pending.num()` 为 2。响应到达后可用 `pending.delete(900)` 删除已核对的条目。

FIFO 的下一项由先后次序唯一确定。非空队列的首项为 `q[0]`，末项为 `q[$]`。`q.pop_front()` 返回并删除首项，`q.size()` 返回当前长度。删除首项后，其余元素的相对下标依次减一。硬件中的存储地址无须随之移动。

### 4.2　边沿前状态的保存

在复位时调用 `q.delete()` 并令 expected 为 00。每个正常上升沿对确定的输入执行代码 4-1。n 是整数，expected 是八位四态变量，保存读寄存器应当具有的值。

**代码 4-1　根据请求预测读输出**

```systemverilog
n = q.size();
if (rd && n > 0)
    expected = q.pop_front();
if (wr && n < 4)
    q.push_back(wdata);
```

队列在语言层面可以继续增长。深度限制由条件 n < 4 实现。未发生读操作时，expected 自然保留最近一次成功读取的数据。V3 可以打印这些预测值，供逐项对照表 2-1。

**例 4.1　满边界处的模型错误**

将第二条判断改为 `if (wr && q.size() < 4)`，再推演第 6 拍。出队前长度为 4，取出 11 后长度已变为 3。重新查询长度会使写 66 获准，队列误变为 [22, 33, 44, 66]。此时读出字节仍正确，模型预测的 full 却已经错误。保存 n 的作用是让两个先后执行的程序语句共享硬件在同一边沿采到的状态。

**本章小结**　参考队列用逻辑次序表示有效数据。模型依据旧长度预测操作，独立于 DUT 内部的物理地址、读写指针与状态标志。

**习题 4.1**　若模型先写后读，且两个判断都直接查询 q.size()，表 2-1 中第一次偏差出现在哪一拍？分别给出错误的队列和读输出。

## 第 5 章　自检测试平台与记分板（V4）

**学习目标**　将参考模型的预测转化为自动判定，检查数据、状态与测试完成条件，区分错误发生的时刻与首次可观察的时刻。

### 5.1　比较对象与采样时刻

记分板（scoreboard）保存期望结果，按接口时序与实际响应匹配并报告差异。这里一次读取在同一上升沿后更新输出，故只用一个 expected 保存期望读值。若一次请求需要若干周期才能返回，期望记录还需保存到相应响应到达为止。

**代码 5-1　上升沿处更新模型，边沿后比较输出**

```systemverilog
@(posedge clk);
n = q.size();
if (rd && n > 0) begin
    expected = q.pop_front();
    reads++;
end
if (wr && n < 4) begin
    q.push_back(wdata);
    writes++;
end
#1;
if (rdata !== expected)
    $fatal(1, "DATA t=%0d expected=%h actual=%h",
           $time, expected, rdata);
if (full !== (q.size()==4) || empty !== (q.size()==0))
    $fatal(1, "FLAGS t=%0d size=%0d", $time, q.size());
```

reads 和 writes 初始为 0，分别记录按规格应当接受的读写次数。前半段依据旧长度预测本次操作，后半段依据新长度检查更新后的标志。每拍都检查 rdata，因而错误的空读更新也能被发现。这里的 1 ns 由实验时钟安排确定，用于在寄存器完成更新后观察稳定值。

### 5.2　四态比较与结束条件

若期望值为 00，观测值为 `0000_000x`，表达式 `rdata != expected` 返回 X。单比特 if 条件为 X 时不会进入报错分支。全不等运算符 `!==` 将 X、Z 也视为可区分的状态，此例中返回 1。若期望和实际的未知位完全相同，`!==` 仍返回 0。对于要求数据必须确定的接口，可另用 `$isunknown(expected)` 检查参考值的合法性。

**例 5.1　写错的字节何时能被发现？**

假设电路在同一拍既接受读又接受写时，将写数据的最低位取反。表 2-1 的第 7 拍满足条件。75 ns 写入的 77 被错误保存为 76，原队首 22 仍能正确读出。随后 85、95 ns 分别读出 33、44。直到 105 ns 读取错误字节，外部读输出才偏离预期。检查器于 106 ns 报告期望 77、实际 76。若仿真在 96 ns 就结束，所有已执行的比较仍可能通过。

对于表 2-1 的定向测试，应在 116 ns 最后一次比较结束后核对累计写入 5 次、读取 5 次、队列为空。空队列也可能出现在一次传输都没有发生的情形，故需要同时检查次数。另设独立的 500 ns 超时过程，可发现测试程序停留在事件等待语句的情况。

**代码 5-2　定向测试的结束条件与独立超时**

```systemverilog
// 以下两句位于最后一次 step 返回之后
if (writes != 5 || reads != 5 || q.size() != 0)
    $fatal(1, "TOTAL");
$finish;
```

```systemverilog
// 模块内独立启动的并行过程
initial begin
    #500;
    $fatal(1, "TIMEOUT");
end
```

**本章小结**　记分板将规格转换为可执行的判定。正确的数据比较依赖于输入历史、观察时刻与四态信息。结束条件限定了这一组测试必须完成的工作量。

**习题 5.1**　一次故障使 DUT 在空读时将 rdata 清零。沿用表 2-1，指出最早出现异常的检查时刻和期望、实际值。若记分板只在成功读出时检查数据，能否发现该故障？

## 第 6 章　用接口组织一次传输（V5）

**学习目标**　区分信号的定义、连接与驱动，能够把一组分散的端口改写为接口。

### 6.1　一次写操作需要几条线

设测试程序要写入 22。它必须让 wr 与 wdata 在同一采样沿有效，还要决定此时是否请求读。若驱动器、监视器和顶层分别维护端口表，每增加一个信号就要检查多处连接。尤其是 wr 与 rd 同为一位，位置互换后位宽检查仍可能通过。

SystemVerilog 的接口（interface）允许把这些有共同用途的信号定义在一起。以下是 V5 的连接关系，省略了时钟生成和复位过程。

~~~systemverilog
interface fifo_if(input logic clk);
    logic rst_n, wr, rd, full, empty;
    logic [7:0] wdata, rdata;
endinterface

module tb;
    logic clk = 0;
    fifo_if bus(clk);
    fifo4 dut(clk, bus.rst_n, bus.wr, bus.rd, bus.wdata,
              bus.rdata, bus.full, bus.empty);
    stimulus test(bus);
endmodule
~~~

fifo_if 是接口类型，bus 是一个实例。dut 与 test 分别是硬件模块和测试模块的实例。顺着 wr 追踪，test 对 bus.wr 赋值，dut 的第三个端口接收这条线上的电平。在反方向上，dut 的第六个端口驱动 bus.rdata，test 读取它。连接本身既不复制数据，也不增加一个时钟周期。

### 6.2　接口与任务的分工

下面将一次驱动单独写成任务。它是对 V5 驱动部分的简化。

~~~systemverilog
module stimulus(fifo_if bus);
    task automatic send(input logic [7:0] d);
        @(negedge bus.clk);
        bus.wr = 1;
        bus.rd = 0;
        bus.wdata = d;
    endtask
    initial begin
        send(8'h22);
        @(negedge bus.clk);
        bus.wr = 0;
    end
endmodule
~~~

假定 10 ns 下降沿解除复位，任务在该沿送出 22，15 ns 上升沿完成采样。任务返回后 wr 仍然为 1。只有 20 ns 的显式撤销才使下一拍不再请求写入。接口保存信号当前值，任务规定信号何时改变。

**小结**　接口统一连接，驱动过程定义波形。**习题 6.1**　若去掉撤销 wr 的语句，从空队列开始，15、25、35 ns 后各有什么数据？

## 第 7 章　从使用者的角度定义方向（V6）

**学习目标**　能够根据每条信号的驱动源写出模块端口视图（modport）。

### 7.1　谁有权改变 full

若测试程序发现 full 提前置位，直接将它写成 0 会干扰被测电路，还可能导致多驱动错误。V5 的普通接口端口没有表达测试程序只读 full 的意图。V6 在接口内部声明视图，并在模块端口处选用它。

~~~systemverilog
// 在 fifo_if 内
modport TB(input clk, rst_n, rdata, full, empty,
           output wr, rd, wdata);
// 使用该视图的模块头
// module stimulus(fifo_if.TB bus);
~~~

| 信号 | 驱动源 | 从 stimulus 看 | 从 FIFO 看 |
|---|---|---|---|
| clk、rst_n | 顶层 | input | input |
| wr、rd、wdata | stimulus | output | input |
| rdata、full、empty | FIFO | input | output |

读表时先确定参照模块。复位由顶层产生，因此测试模块和 FIFO 都接收它。若把复位发生器移入 stimulus，TB 视图中的 rst_n 就应改为 output，同时移除原来的顶层驱动。

### 7.2　方向正确仍可能出错

假设两个 stimulus 实例都使用 TB 视图连接同一条总线，一个发送 22，另一个发送 33。两者从各自的视图看都有输出权限，系统却缺少唯一驱动源。设计测试平台时应同时检查局部方向和顶层实例连接。视图也没有规定在上升沿之前还是之后改变数据，这就是下一章的问题。

**小结**　方向取决于信号相对于当前模块的流向。**习题 7.1**　为只观察读写请求、数据、复位和标志的模块声明 MON 视图。它能否把 rd 拉低以暂停测试？

## 第 8 章　同一时刻内的先后次序

**学习目标**　区分输入竞争和过早比较，解释为何波形上同为 65 ns 的两个读数可能不同。

### 8.1　先看一次成功的读

65 ns 之前队首为 11，rdata 为 00，读请求已建立。DUT 执行下列非阻塞赋值（nonblocking assignment，NBA）。

~~~systemverilog
if (get) begin
    rdata <= mem[rp];
    rp    <= rp + 1'b1;
end
~~~

在上升沿，右侧先用旧 rp 取出 11，左侧的更新排入 NBA 区。若测试模块同时执行 `@(posedge clk); $display("%h", rdata);`，它在本例中读到 00。即使 DUT 的过程先运行，赋值仍在等待更新。此处的错误有确定的成因。

另一种情形是测试模块在同一个上升沿用阻塞赋值改变 rd。两个模块的过程均可在活动区运行，执行顺序没有保证，DUT 可能采到旧请求或新请求。这种结果依赖执行顺序的现象称为竞争（race）。

### 8.2　时间槽内的事件区

仿真器在推进到下一物理时刻之前，先处理当前时刻的事件。下表仅列出与本例有关的区域。事件可引起新的求值，表格省略了迭代过程。

| 区域 | 在本例中需要了解的动作 |
|---|---|
| Preponed（预采样区） | 对应本时间槽开始前的稳定值 |
| Active（活动区） | 执行模块中的边沿过程，计算非阻塞赋值右侧 |
| Inactive（非活动区） | 恢复模块中经过程延迟 #0 挂起的进程 |
| NBA（非阻塞更新区） | 更新 rdata、rp、used 等寄存器，组合逻辑随之重新求值 |
| Observed（观察区） | 显式 input #0 的时钟块在此采样 |
| Reactive 与 Re-NBA | 包含响应式过程及本例同时钟事件的零偏移同步驱动更新 |
| Postponed（推迟区） | $strobe 等可报告该时间槽末的值 |

在模块过程里插入 `#0;` 只把检查移到 Inactive，仍早于 NBA。V4 使用 `#1;`，在本书 1 ns 的时间单位下，这会把比较移到 66 ns。它可行的前提是设计已经稳定且下一次有关的变化尚未发生。若改变时钟周期，就应重新审视这个前提。

**小结**　输入要在采样前稳定，响应要在更新后检查。**习题 8.1**　把 V4 中的 #1 改成 #0，第一次成功读时，期望和实际各是多少？先执行 DUT 能否修复？

## 第 9 章　用时钟块规定观察和驱动时刻（V7）

**学习目标**　根据时钟块（clocking block）的偏移量，把请求和响应配到正确的周期。

### 9.1　同一条线的两个视角

~~~systemverilog
clocking drv_cb @(posedge clk);
    default output #0;
    output wr, rd, wdata;
endclocking
clocking mon_cb @(posedge clk);
    default input #1step;
    input rst_n, wr, rd, wdata, rdata, full, empty;
endclocking
modport TB(clocking drv_cb, clocking mon_cb);
~~~

驱动器在 `@(bus.drv_cb)` 后通过 `bus.drv_cb.rd <= 1;` 发出读请求。这里 output #0 指相对本次时钟事件零偏移。同步驱动在本例的 Re-NBA 区更新，当前边沿的 DUT 已采完输入，故这次请求供下一上升沿使用。

监视器在 `@(bus.mon_cb)` 后读取 `bus.mon_cb.rd`。input #1step 取边沿前一个全局仿真精度步的值，等效于当前时间槽的预采样值。在全局精度为 1 ps 时，65 ns 事件对应 64.999 ns 的取样。它与延迟 1 ns 或等待一拍的含义均不同。

![55 ns 发出读请求，65 ns 接受，75 ns 观察读回值](week2_practice/figures/timing.svg)

**图 9-1**　图中 65 ns 的取样同时包含当前请求与上一次响应。65 ns 更新后的 11 一直保持到 75 ns 边沿前。

### 9.2　为什么先比较再预测

| 事件 | mon_cb 读到的 rdata | 应执行的检查 | 随后根据本次请求预测 |
|---|---|---|---|
| 55 ns | 00 | 第 4 拍写满后的状态 | 拒绝 55，保持 00 |
| 65 ns | 00 | 第 5 拍被拒后的状态 | 读出 11，拒绝 66 |
| 75 ns | 11 | 第 6 拍读出的 11 | 读出 22，写入 77 |
| 85 ns | 22 | 第 7 拍读出的 22 | 读出 33 |

设第 k 个请求为 Uₖ，第 k 拍更新后的状态为 Sₖ。边沿前的快照给出 Uₖ 和 Sₖ₋₁ 的可见输出。先用旧模型核对输出，再将 Uₖ 应用于旧模型，得到 Sₖ。交换这两步就会用未来的预测检查过去的响应。

若采用显式 input #0，时钟块在 Observed 区采样，本例可以看到当前 NBA 更新后的 rdata。不过此时 full、empty 也可能已改变。例如写入第四个字节后 full 已为 1，据此倒推该次写被拒就错了。需要同拍检查时，可分别保存边沿前请求和边沿后响应。不要把原始 bus.rdata 与时钟块的采样值混用。

**小结**　偏移量决定所见数据属于哪一拍。**习题 9.1**　115 ns 执行最后一次空读。为何还需要 125 ns 的事件？若空读清零，会在何时看到什么差异？

## 第 10 章　把一笔测试拆成五项职责（V8）

**学习目标**　从一次测试的输入和输出判断各项工作应放在哪个过程。

![用例经过驱动器到达 FIFO，监视器分别向模型与记分板提供请求和响应](week2_practice/figures/architecture.svg)

**图 10-1**　两条路径在记分板相遇。参考模型独立计算期望，监视器提供实测值。

### 10.1　谁能证明请求确实到达了接口

假设用例要求写 77，驱动器却误送 76。若模型直接使用用例中的 77，比较失败时难以区分驱动错误与存储错误。V8 的监视器从接口采集 76，模型按 76 入队。若 DUT 正确读回 76，数据比较会通过。由此可见，还需要把请求记录与用例意图另作比对，才能发现这类驱动错误。

| 过程 | 接收什么 | 产生什么 |
|---|---|---|
| testcase（测试用例） | 场景和顺序 | 一串 driver 调用 |
| driver（驱动器） | 写、读、数据三个参数 | 有明确时刻的接口波形 |
| monitor（监视器） | 时钟块快照 | 本拍请求和上拍响应 |
| reference_model（参考模型） | 观察到的请求、模型原有队列 | 新队列与期望读数据 |
| scoreboard（记分板） | 期望值与实测响应 | 对比结果和失败信息 |

### 10.2　并行与顺序

用例和监视器由两个 initial 过程并行启动。监视器内部则顺序调用记分板与参考模型。下列等价伪代码省略复位检查的细节。

~~~text
等待 5 ns 的复位边沿
对 k = 0 到 11 依次执行
    等待下一次监视时钟事件
    若 k = 0，检查复位结果，否则核对第 k 拍响应
    若 k < 11，按第 k+1 拍的请求更新模型
核对写入数、读出数和队列余量
~~~

在 15 ns，模型尚未处理任何请求，检查的是复位输出。125 ns 只核对最后一笔结果。循环的两个端点各省去一种操作。完整代码见本文附录 B。

**小结**　五项职责只需两个并发过程即可实现。**习题 10.1**　若把用例和监视器放进同一个 initial，依次调用 testcase() 和 monitor()，会漏掉什么？

## 第 11 章　沿数据通路追踪字节 77

**学习目标**　用同一事务解释物理地址、逻辑队列和观察时间之间的对应关系。

### 11.1　空出的位置怎样复用

连续写入 11、22、33、44 后，两个两位指针都回到地址 0，used 为 4。以下状态均取上升沿更新并稳定以后。队列左端为下次读出的字节。

| ns | 实际接受 | rp | wp | 逻辑队列 | rdata |
|---:|---|---:|---:|---|---|
| 55 | 无 | 0 | 0 | 11 22 33 44 | 00 |
| 65 | 读 | 1 | 0 | 22 33 44 | 11 |
| 75 | 读和写 | 2 | 1 | 33 44 77 | 22 |
| 85 | 读 | 3 | 1 | 44 77 | 33 |
| 95 | 读 | 0 | 1 | 77 | 44 |
| 105 | 读 | 1 | 1 | 空 | 77 |
| 115 | 无 | 1 | 1 | 空 | 77 |

65 ns 读出 11 后，mem[0] 仍可保存 11，队列却已不再包含它。75 ns 的读地址是 1，写地址是 0，77 覆盖了已经失效的 11。此后按地址 2、3、0 读出 33、44、77。模型只需在队尾追加 77，完全不必模仿指针回绕。

### 11.2　比较两个平台的记录

V4 在 106 ns 检查 105 ns 的读出结果。V8 在 115 ns 的时钟块事件检查同一结果。两条记录应按请求序号对齐。十一拍共请求写七次、读七次。55 和 66 两个字节被拒，首尾两次空读被拒，故有效写读均为五次。仅检查最终长度为零，连一次也没有传输的错误测试也可能通过。

**小结**　数据的逻辑顺序由有效操作决定。**习题 11.1**　若 75 ns 将 77 错写到地址 1，保持其他状态变化正确，最早哪次读能暴露错误？假定读写同址时读到旧值。

## 第 12 章　用已知故障检验检查器（V9）

**学习目标**　从首个失败点逆推错误发生的位置，区分 DUT 故障与测试平台故障。

### 12.1　构造能暴露覆盖错误的序列

V9 使用下降沿驱动、上升沿后 1 ns 检查的方式，以便在 Icarus Verilog 中复现。每个实验从正确版本重新开始，只改变一处行为。基准序列如下，每个操作占一拍。

1. 写 12，读出 12。随后写 34，同时读和写 A5，再读一次。五拍内应依次读出 12、34、A5。
2. 连写 01 至 04，满时试写 99，读一次，再写 05，最后连续读四次。十一次操作应读出 01 至 05。
3. 写 C7，下一拍拉低 rst_n 并同时请求读与写 D8，随后解除复位并读。三拍结束时应为空，读数据为 00。

### 12.2　实测记录

基准运行得到 `PASS checks=19`。下表记录各独立实验首次报错的检查点。时间以 ns 计，箭头左侧为期望值，右侧为实测值。

| 改变的行为 | 时间 | 比较结果 | 修正依据 |
|---|---:|---|---|
| 用寄存器保存旧 used 的满判断 | 96 | full 1 → 0 | 用当前计数译码，或寄存下一态判断 |
| 将空条件改为 used 等于 1 | 16 | empty 0 → 1 | 只有零项时为空 |
| 满写被拒仍推进 wp | 136 | rdata 02 → 05 | 只在接受写入时推进 |
| 同时读写时翻转写数据最低位 | 56 | rdata A5 → A4 | 完整保存八位数据 |
| 同时成功读写仍增加计数 | 56 | empty 1 → 0 | 两项操作对计数的贡献抵消 |
| 复位前余一项时保留计数 | 186 | empty 1 → 0 | 同步复位优先清空 |
| 检查器在 NBA 前比较新响应 | 25 | rdata 12 → 00 | 等更新稳定后再检查 |

**算例**　136 ns 的 05 来自何处？95 ns 写满后 wp 为 0。105 ns 拒绝 99，错误电路却让 wp 变成 1。115 ns 读走地址 0 的 01，125 ns 把 05 写进地址 1，覆盖未读的 02。135 ns 读地址 1，136 ns 才报告错误。定位时应从失败的读地址向前追溯最后一次写，再检查该写地址的来源。

最后一行只修改了检查时刻。V8 附录中的 BUG_SAMPLE 也可演示同一错误，按第 9 章手推，65 ns 会把 00 与 11 比较。两个实验使用不同序列，时间不能互换。

**小结**　报错说明某项观察与预测不一致，根因可能早于报错多拍。**习题 12.1**　若在拒绝 99 后直接读空，省去写 05，能否仅凭输出检测写指针错误？

## 第 13 章　如何评价一次验证

**学习目标**　用可复现的证据限定结论，并设计补充测试。

### 13.1　从结果回到规格

| 范围 | 本次证据 | 结论的边界 |
|---|---|---|
| V1～V4 | Icarus Verilog 运行，十一拍请求的响应记录一致 | 只比较了给定激励，V1 的人工观察不能取代自检 |
| V5～V8 | pyslang 静态编译与展开无错误 | 未完成动态仿真，时钟块时序为推演 |
| V9 | 基准通过，六种设计故障和一种采样错误均被检出 | 只说明对这些故障敏感，不能换算成功能覆盖率 |

### 13.2　独立实验

将实验条件改为仅余一项时连续三拍同时读写。先写入 80，再依次送入 81、82、83，最后只读一次。列出每拍的预期读数据、队列和空标志。增加一个检查，确保中间三拍都确实发生了双向传输。考虑一种即使计数正确仍会失败的实现。

今后将这套方法迁移到串行通信接口时，驱动器需要把一个字节展开为多位波形，监视器要从波形恢复字节。参考模型仍可保存有序字节，记分板则应根据传输完成事件比较，并给等待设置上限。

**小结**　验证报告应说明激励、观察时刻、检查内容和未测范围。**习题 13.1**　完成上述独立实验，并解释只检查 empty 的局限。

## 习题解答

**1.1**　第一拍读出 A1 并写入 B2，队列为 [B2]，rdata 为 A1，empty 为 0。第二拍读出 B2 后队列为空，rdata 为 B2，empty 为 1。第三拍空读被拒绝，读数据和空标志保持。若第一拍错误地把两个请求都忽略，长度也保持 1，但队列仍为 [A1]，读输出仍为 00。

**2.1**　65 ns 边沿前的旧值为 00。66 ns 已更新为 11，76 ns 已更新为 22。第 6 拍第一次成功读取，若直接拿旧值与新期望值比较，会把 00 与 11 的差异误报为读数据错误。

**3.1**　两次返回值依次为 `10'b10_1010_0101`、`10'b01_0000_0000`。两次函数调用不推进时间。第一次任务在 10 ns 驱动，15 ns 被采样，16 ns 返回。第二次任务在 20 ns 驱动，25 ns 被采样。

**4.1**　第 1 拍原队列为空。先写 11 再查询长度会得到 1，因而误读刚写入的 11。错误队列为空，预测数据为 11。正确队列为 [11]，预测数据保持 00。

**5.1**　第 1 拍的空读前 rdata 已为 00，错误清零与保持相同。第 11 拍之前 rdata 为 77，故在 116 ns 首次检出差异，期望 77，实际 00。只在成功读取时比较的检查器跳过这两次空读，无法检测该故障。

**6.1**　依次为 [22]、[22,22]、[22,22,22]。每个上升沿都重新判断电平，持续有效三拍就请求三次。

**7.1**　`modport MON(input clk, rst_n, wr, rd, wdata, rdata, full, empty);`。所有信号均为输入，暂停操作须由驱动器完成。

**8.1**　期望 11，实际 00。DUT 即使先执行也只把更新排入 NBA，Inactive 中的检查依然过早。

**9.1**　115 ns 边沿前看到的是 105 ns 的结果。125 ns 才检查空读后的保持行为，若错误清零，将看到期望 77、实际 00。

**10.1**　testcase 送出空闲请求才返回，监视器此时才开始等待，已漏掉复位和全部有效请求，会把后续空闲周期误当成测试序列。

**11.1**　75 ns 仍读到旧的 22。错误写入地址 1 后，地址 0 仍为 11。105 ns 应读出 77 却读到 11，V4 在 106 ns 检出，V8 应在 115 ns 检出。

**12.1**　不能。错误只改变 wp，后续读仍按原 rp 和计数进行。要让错误指针影响可见数据，必须再写入并读取有关地址。

**13.1**　从复位状态开始，表中各值取边沿更新后。

| 操作 | rdata | 队列 | empty |
|---|---|---|---|
| 写 80 | 00 | [80] | 0 |
| 读并写 81 | 80 | [81] | 0 |
| 读并写 82 | 81 | [82] | 0 |
| 读并写 83 | 82 | [83] | 0 |
| 读 | 83 | 空 | 1 |

中间每拍先检查采样到的 wr、rd 均为 1，写数据与计划一致，旧队列长度为 1，且 full、empty 均为 0。累计这类事件并要求总数为 3。再逐项核对读回序列 80、81、82、83。若电路在双向请求时同时忽略两项操作，长度一直正确，但第一次双向传输后 rdata 仍为 00，数据检查立即失败。

## 附录 A　完整的同步 FIFO

~~~systemverilog
`timescale 1ns/1ps
module fifo4(
    input logic clk, rst_n, wr, rd,
    input logic [7:0] wdata,
    output logic [7:0] rdata,
    output logic full, empty
);
    logic [7:0] mem [0:3];
    logic [1:0] wp, rp;
    logic [2:0] used;
    assign full  = (used == 4);
    assign empty = (used == 0);
    wire put = wr && !full;
    wire get = rd && !empty;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            wp <= 0; rp <= 0; used <= 0; rdata <= 0;
        end else begin
            if (put) begin
                mem[wp] <= wdata;
                wp <= wp + 1'b1;
            end
            if (get) begin
                rdata <= mem[rp];
                rp <= rp + 1'b1;
            end
            if (put && !get) used <= used + 1'b1;
            if (get && !put) used <= used - 1'b1;
        end
    end
endmodule
~~~

## 附录 B　完整的分层测试平台

下例采用固定的启动复位和十一拍激励。运行中再次复位需要另加清空模型和重新对齐检查的逻辑。默认不定义 BUG_SAMPLE。

~~~systemverilog
`timescale 1ns/1ps
interface fifo_if(input logic clk);
    logic rst_n, wr, rd, full, empty;
    logic [7:0] wdata, rdata;
    clocking drv_cb @(posedge clk);
        default output #0;
        output wr, rd, wdata;
    endclocking
    clocking mon_cb @(posedge clk);
        default input #1step;
        input rst_n, wr, rd, wdata, rdata, full, empty;
    endclocking
    modport TB(clocking drv_cb, clocking mon_cb);
endinterface

module tb;
    logic clk = 0;
    always #5 clk = ~clk;
    fifo_if bus(clk);
    fifo4 dut(clk, bus.rst_n, bus.wr, bus.rd, bus.wdata,
              bus.rdata, bus.full, bus.empty);
    stimulus test(bus);
    initial begin
        bus.rst_n = 0;
        @(negedge clk); bus.rst_n = 1;
    end
    initial begin #500; $fatal(1,"TIMEOUT"); end
endmodule

module stimulus(fifo_if.TB bus);
    logic [7:0] q[$];
    logic [7:0] expected = 0;
    int writes = 0, reads = 0;

    task automatic driver(input logic w, r, input logic [7:0] data);
        @(bus.drv_cb);
        bus.drv_cb.wr <= w;
        bus.drv_cb.rd <= r;
        bus.drv_cb.wdata <= data;
    endtask

    task automatic testcase;
        driver(1,1,8'h11);  // Empty: write only.
        driver(1,0,8'h22);
        driver(1,0,8'h33);
        driver(1,0,8'h44);
        driver(1,0,8'h55);  // Full: reject.
        driver(1,1,8'h66);  // Full: read only.
        driver(1,1,8'h77);  // Both accepted.
        repeat (4) driver(0,1,0);  // Drain, then one empty read.
        driver(0,0,0);  // Idle after the last request.
    endtask
    initial testcase();

    task automatic reference_model(input logic w, r, input logic [7:0] data);
        int n;
        n = q.size();
        if (r && n>0) begin
            expected = q.pop_front();
            reads++;
        end
        if (w && n<4) begin
            q.push_back(data);
            writes++;
        end
    endtask

    task automatic scoreboard(input logic [7:0] value, input logic f, e);
        $display("TRACE %0d %h %b %b",$time,value,f,e);
        if (value !== expected)
            $fatal(1,"DATA t=%0d expected=%h actual=%h",$time,expected,value);
        if (f !== (q.size()==4) || e !== (q.size()==0)) $fatal(1,"FLAGS");
    endtask

    task automatic monitor;
        @(bus.mon_cb); // 5 ns: reset sampled by DUT.
        for (int k=0; k<=11; k++) begin
            @(bus.mon_cb);
            if (k==0) begin
                if ({bus.mon_cb.full,bus.mon_cb.empty,bus.mon_cb.rdata}
                    !== 10'h100) $fatal(1,"RESET");
            end else scoreboard(bus.mon_cb.rdata,bus.mon_cb.full,bus.mon_cb.empty);
            if (k<11) begin
                reference_model(bus.mon_cb.wr,bus.mon_cb.rd,bus.mon_cb.wdata);
`ifdef BUG_SAMPLE
                if (bus.mon_cb.rdata !== expected)
                    $fatal(1,"EARLY_SAMPLE t=%0d expected=%h actual=%h",
                           $time,expected,bus.mon_cb.rdata);
`endif
            end
        end
    endtask

    initial begin
        monitor();
        if (writes!=5 || reads!=5 || q.size()!=0) $fatal(1,"TOTAL");
        $display("PASS writes=%0d reads=%0d remaining=%0d",writes,reads,q.size());
        $finish;
    end
endmodule
~~~

## 延伸阅读

- [IEEE 1800-2017](https://fpga.mit.edu/6205/_static/F25/documentation/1800-2017.pdf#page=350) 第 4、14、25 章分别讨论仿真调度、时钟块与接口。[Verification Academy 的采样讨论](https://verificationacademy.com/forums/t/input-sampling-for-clocking-blocks/41134)可用于对照不同输入偏移。
- [OpenTitan 验证方法](https://opentitan.org/book/doc/contributing/dv/methodology/index.html)与[同步 FIFO 实现](https://github.com/lowRISC/opentitan/blob/master/hw/ip/prim/rtl/prim_fifo_sync.sv)可用于练习从工程接口重新提取验证点。本文的满空策略仅适用于第 1 章约定。
- 对照阅读 [SystemVerilog 测试平台示例](https://verificationguide.com/systemverilog/systemverilog-testbench/)和 [FIFO 验证项目](https://github.com/Muhammed-Karam/Synchronous-FIFO-Verification)时，可分别标出谁产生激励、谁采样、谁计算期望。
