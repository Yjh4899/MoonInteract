# 匹配器基准测试

从仓库根目录运行以下命令。Linux 上需要 MoonBit、C 编译器和 Python 3。只测纯匹配逻辑时，也可以传入 --target js 并使用 Node.js。

~~~sh
python3 scripts/benchmark.py --output mooninteract-benchmark.json
~~~

脚本先编译 Release 版本，接着对每组输入预热一次，再交错运行五轮。每个样本包含八次匹配，并使用单调时钟测量整次命令，包含进程启动。结果保留原始纳秒数据、每组的中位数、工具链、CPU 和提交 ID。

| 用例 | 输入 |
| --- | --- |
| exact_incremental | 16 个候选，约 32 KiB 输出。命中提示跨两次读取。 |
| exact_rescan_reference | 相同输入、候选和切块。参考路径在每次读取后重新搜索已有输出。 |
| regex_rescan_capture | 约 8 KiB 输出，直到最后才出现需要捕获的编号。 |
| sgr_stream | 1,024 段带样式输出，检查可见字节数和原始位置映射。 |

每次样本都校验匹配结果。CI 会生成并上传 mooninteract-benchmark，不设固定耗时阈值。参考路径只用于比较精确匹配策略。数据未包含 PTY 传输、程序执行或 CI 排队的耗时。比较数字时，应使用相同目标、工具链和执行环境。
