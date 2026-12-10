# IC 验证实习准备计划（10 周）

> 目标：10 周内产出一个能写进简历的 UVM 验证项目，并补齐 4 份 JD 的核心技能。
> 参考 JD：英飞凌（AMS）、泰则半导体、拾光科技、嘉楠科技。
> 时间投入：每周 10–15 小时。

---

## 0. 目标与背景

### 0.1 目标岗位

芯片验证实习生（数字 IC 验证方向）。

### 0.2 从 4 份 JD 提炼的核心技能

| 技能 | 重要度 | 说明 |
| --- | --- | --- |
| SystemVerilog | ⭐⭐⭐ | 验证语言，一切的地基 |
| UVM 验证方法学 | ⭐⭐⭐ | 3/4 份 JD 点名要 |
| 覆盖率（功能/代码） | ⭐⭐⭐ | 验证质量的度量 |
| SVA 断言 | ⭐⭐ | 嘉楠加分，其他隐含 |
| AMBA 总线（APB/AHB/AXI） | ⭐⭐⭐ | 3/4 份 JD 点名 |
| 仿真工具 VCS/Verdi/Questa | ⭐⭐⭐ | 硬门槛，用 EDA Playground 代替 |
| Linux 常用命令 | ⭐⭐ | 嘉楠要求 |
| 脚本 Python/Tcl/Perl/Shell | ⭐⭐ | 4/4 份 JD 都提 |
| 约束随机验证 CDV | ⭐⭐ | 嘉楠加分、拾光要求随机激励 |
| makefile / 流程自动化 | ⭐ | 嘉楠加分 |

### 0.3 当前水平 vs 目标

| 项 | 当前 | 目标 |
| --- | --- | --- |
| Verilog RTL | ✅ 已会（读模块、写定向 tb） | 熟练 |
| SystemVerilog 验证 | ❌ 没学 | 能写类化 tb |
| UVM | ❌ 没学 | 会搭基本环境 |
| 覆盖率 / SVA | ❌ 没学 | 能跑覆盖率报告、写断言 |
| AMBA | ❌ 没学 | 懂 APB，了解 AHB/AXI |
| 工具 | 只有 Icarus | Icarus + EDA Playground + Linux + Python |

---

## 1. 工具准备

| 工具 | 用途 | 行动 |
| --- | --- | --- |
| Icarus Verilog + GTKWave | 读 RTL、Verilog 定向 tb | ✅ 已有 |
| **EDA Playground**（edaplayground.com） | 跑 SV 类化 tb、UVM、SVA、覆盖率（在线 VCS/Questa） | 注册账号，选 "SystemVerilog/UVM" 模板 |
| Linux（WSL 或虚拟机） | 熟悉常用命令 | 装 WSL2 或 Ubuntu |
| Python | 处理日志/文本、写小脚本 | 学基础 + 正则 + 文件读写 |

> ⚠️ Icarus **不支持 UVM、完整 SVA、类随机**，所以第 2 周起验证主体全部在 EDA Playground 上做。

---

## 2. 10 周详细计划

### 第 1 周 —— RTL 基础收尾

**目标**：补上验证最常考的 RTL 概念（FIFO 空满、CDC）。

- [ ] 学 **FIFO 空/满判断**：读指针写指针、空满标志、格雷码指针（结合已学的 bin2gray/gray2bin）
- [ ] 学 **跨时钟域 CDC**：亚稳态、两级同步（`cdc_data.sv`）、单周期 strobe 同步（`cdc_strobe.sv`）
- [ ] 补完 edge_detect / bin2gray / gray2bin / clk_divider 的学习笔记

**产出**：RTL 阅读笔记一套。
**检查点**：能不看代码讲清"FIFO 为什么用格雷码指针"、"两级同步怎么消除亚稳态"。

---

### 第 2–3 周 —— SystemVerilog 验证语言

**目标**：掌握 SV 验证语言核心，能用 class 写测试平台。

**第 2 周（数据类型 + 过程 + interface）**
- [ ] `logic`/`bit`、`enum`、`struct`、`typedef`
- [ ] 动态数组、队列、关联数组
- [ ] `always_comb` / `always_ff` / `always_latch`
- [ ] `interface`、`modport`、`clocking block`
- [ ] `task`/`function`

**第 3 周（面向对象 + 随机 + 覆盖率）**
- [ ] `class`、继承、多态
- [ ] `rand` / `randc`、`constraint`、`solve...before`
- [ ] `mailbox`、`semaphore`、`event`
- [ ] `covergroup`、`coverpoint`、`cross`
- [ ] 边学边在 EDA Playground 敲代码跑

**产出**：SV 练习代码（class、random、covergroup 各一份）。
**检查点**：能写一个 `class` 用 `rand` 生成约束随机数据，并用 `covergroup` 收集覆盖率。

---

### 第 4–5 周 —— UART 项目 Layer 1–2

**目标**：做出第一个可跑的 SV 验证平台。

**第 4 周（Layer 1：读 DUT + 定向 tb）**
- [ ] 拆解 `uart_tx`/`uart_rx` 的帧时序：start bit / 8 data / stop bit、波特率计数、过采样
- [ ] 用 Icarus 写定向 tb，看 TX 串行波形、RX 还原
- [ ] 列测试点：全数据域、不同波特率、连续帧、错误 start bit

**第 5 周（Layer 2：SV 类化 tb）**
- [ ] driver：按 UART 时序驱动串行线
- [ ] monitor：采样串行线、重组字节
- [ ] scoreboard：收发数据自动比对
- [ ] covergroup：数据值、波特率、连续帧
- [ ] 在 EDA Playground 跑通

**产出**：UART 的 SV 类化验证平台（scoreboard + coverage）。
**检查点**：随机发 1000 个字节，scoreboard 报 0 mismatch，覆盖率报告能打开。

---

### 第 6–7 周 —— UVM + AMBA

**目标**：会搭 UVM 环境、懂 APB 协议。

**第 6 周（UVM 基础）**
- [ ] `uvm_component` / `uvm_object`、`uvm_sequence_item`
- [ ] `uvm_driver` / `uvm_monitor` / `uvm_sequencer` / `uvm_scoreboard`
- [ ] `uvm_agent` / `uvm_env` / `uvm_test`
- [ ] `uvm_sequence`、`start_item`/`finish_item`
- [ ] TLM：`uvm_analysis_port`、`uvm_tlm_fifo`
- [ ] factory（`create`/`override`）、`config_db`、`phase` 机制

**第 7 周（AMBA + 迁移）**
- [ ] APB 协议：PSEL/PENABLE/PADDR/PWDATA/PRDATA/PREADY/PSLVERR、setup/access 两拍、无等待/有等待
- [ ] AHB/AXI 概览（突发、多通道、outstanding）
- [ ] 把第 5 周的 UART 验证平台迁移成 UVM 版本

**产出**：UART 的 UVM 环境 + APB 协议笔记。
**检查点**：能画 APB 写/读时序图，能讲清 UVM 各组件职责和 TLM 通信。

---

### 第 8–9 周 —— APB-UART 完整项目（Layer 3–4）

**目标**：做出完整简历项目（AMBA + UVM + SVA + 覆盖率）。

**第 8 周**
- [ ] 给 UART 加 APB 接口（寄存器：数据、状态、波特率分频、使能），做成 APB-UART DUT
- [ ] 搭 UVM 环境：agent（driver/monitor/sequencer）+ scoreboard + coverage collector
- [ ] 写随机序列 + 定向 testcase

**第 9 周**
- [ ] 写 SVA 断言：APB 时序、帧格式、寄存器访问
- [ ] 跑功能覆盖率 + 代码覆盖率，出报告
- [ ] 写 README（架构图、验证计划、覆盖率结果）

**产出**：完整 UVM 项目（代码 + 文档 + 覆盖率报告）。
**检查点**：功能覆盖率达标，README 能讲清"我验了什么、怎么验、覆盖率多少"。

---

### 第 10 周 —— 工具 + 面试 + 简历

- [ ] Linux 常用命令：`ls/cd/grep/find/awk/sed/chmod/管道/重定向`、`make`
- [ ] Python：正则、文件读写、写一个小日志分析脚本
- [ ] makefile：写一个能一键编译/跑仿真/出报告的 Makefile
- [ ] 面试八股（见 §5）
- [ ] 简历润色（验证视角，见 §6）

**产出**：简历 + 面试准备清单。
**检查点**：能不看资料回答 §5 的八股。

---

## 3. 项目主线（4 层递进）

```
Layer 1  读 DUT spec + Verilog 定向 tb（Icarus）
Layer 2  SystemVerilog 类化 tb：rand + scoreboard + covergroup（EDA Playground）
Layer 3  迁移到 UVM：agent/driver/monitor/scoreboard
Layer 4  SVA 断言 + 功能/代码覆盖率报告 + 文档
```

**实习岗做到 Layer 2 就有竞争力，做到 Layer 3 很有优势，Layer 4 是加分项。**

---

## 4. 面试八股清单（对应 JD 关键词）

### RTL / 数字电路
- [ ] 阻塞 `=` vs 非阻塞 `<=`，什么时候用哪个
- [ ] `reg` vs `wire` vs `logic`
- [ ] 同步复位 vs 异步复位（看 `always @()` 里有没有 `negedge rst`）
- [ ] FIFO 空/满判断（格雷码指针、为什么跨时钟域用格雷码）
- [ ] 跨时钟域：亚稳态、两级同步、握手

### SystemVerilog
- [ ] `logic` 四态、`bit` 二态
- [ ] `rand` vs `randc`、`constraint`、`solve...before`
- [ ] `mailbox` vs `semaphore`
- [ ] `interface`、`modport`、`clocking block`

### UVM
- [ ] `uvm_component` vs `uvm_object`
- [ ] `uvm_driver`/`uvm_monitor`/`uvm_sequencer`/`uvm_scoreboard` 各自职责
- [ ] `uvm_agent` 是"主动 agent"还是"被动 agent"
- [ ] factory、`config_db`、TLM 通信
- [ ] phase 机制（build/connect/run）

### 验证方法
- [ ] 功能覆盖率 vs 代码覆盖率
- [ ] 覆盖率驱动验证（CDV）流程
- [ ] SVA：立即断言 vs 并发断言、`|->` vs `|=>`

### 协议
- [ ] APB 读写时序（setup/access）
- [ ] AHB/AXI 基本特点（AXI 五个通道）

---

## 5. 简历项目模板（验证视角）

> **APB 接口 UART 控制器功能验证**（SystemVerilog + UVM）
> - 搭建 UVM 验证环境（agent/driver/monitor/sequencer/scoreboard/coverage collector）；
> - 约束随机生成激励，覆盖 0–255 全数据域、4 种波特率、背靠背连续帧；
> - 编写 SVA 断言检查 APB 时序与 UART 帧格式；
> - 功能覆盖率 100%，代码覆盖率 90%+；
> - 使用 EDA Playground（VCS/Questa）仿真，脚本（Python/Shell）处理回归日志。

**动词用"搭建/编写/验证/覆盖"，名词用"环境/激励/比对/断言/覆盖率"，不要写"实现/设计"。**

---

## 6. 进度打卡表

- [ ] 第 1 周：FIFO/CDC 概念 + RTL 笔记
- [ ] 第 2 周：SV 数据类型 + interface
- [ ] 第 3 周：SV class/random/covergroup
- [ ] 第 4 周：UART 读 spec + 定向 tb
- [ ] 第 5 周：UART SV 类化 tb（scoreboard + coverage）
- [ ] 第 6 周：UVM 基础
- [ ] 第 7 周：APB + UART 迁移 UVM
- [ ] 第 8 周：APB-UART DUT + UVM 环境
- [ ] 第 9 周：SVA + 覆盖率报告 + README
- [ ] 第 10 周：Linux/Python/makefile + 简历 + 八股
