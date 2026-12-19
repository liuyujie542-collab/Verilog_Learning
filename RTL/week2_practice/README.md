# 四字节同步 FIFO 验证实验

各版本独立编译，共用 rtl/fifo.sv。V1～V4 依次引入定向测试、任务与函数、队列模型和记分板。V5～V8 依次增加接口、端口视图、时钟块和分层任务。V9 使用独立的 19 拍序列检验检查器。

在本目录运行以下命令，需要 Python 3.7+ 和 PATH 中的 iverilog、vvp。

~~~sh
iverilog -g2012 -s tb -o fifo.vvp rtl/fifo.sv V4_scoreboard/tb.sv
vvp fifo.vvp
python V9_debug/regress.py
~~~

V4 应报告五写、五读、零剩余。V9 脚本在临时目录中运行，基准应通过，其余七行 FATAL 是有意注入故障后的预期结果。脚本退出码为零表示各项均符合预期。要保留 debug.vcd，可将第一条命令的测试文件换为 V9_debug/tb.sv 并运行 vvp。

V5～V8 仅通过静态检查。动态运行需支持对应 SystemVerilog 接口和时钟块的仿真器，每次编译一个版本，顶层为 tb。
