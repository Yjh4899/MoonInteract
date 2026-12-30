# MoonInteract 验收指南

仓库面向 Linux Native。发布包可直接运行，源码构建需要 MoonBit 和 C 编译器。完整示例还需 Python 3 和 SQLite 命令行程序。

## 使用发布包快速验收

[浏览器回放](https://yjh4899.github.io/MoonInteract/) 使用 v0.1.17 的 Linux x86-64 发布包。每个场景直接运行一次取得 --trace 报告，再使用 util-linux script 和 tee 录制一次终端文本，比对两次步骤、分支和状态。录制时开启输入回显并移除回车符。网页按步骤重放，原始数据见 [records.js](records.js)。在 Debian 12 上安装 Python 3、sqlite3 和 util-linux 后，从仓库根目录运行 `python3 scripts/capture_demo.py /path/to/mooninteract` 可重新采集。SQLite 版本行随环境变化。

终验使用 [v0.1.17](https://github.com/Yjh4899/MoonInteract/releases/tag/v0.1.17)，对应源码 [145eead](https://github.com/Yjh4899/MoonInteract/tree/145eeada4792370bc10592c722ef569cf6f6f83c)。[Mooncakes 会话库](https://mooncakes.io/docs/Yjh4899/mooninteract@0.1.17) 与 CLI 版本一致。复验脚本和独立示例见下方[源码验收](#在干净环境从源码复现)。

Linux x86-64 下可以下载并解包 Release 中的 mooninteract-linux-x86_64.tar.gz，直接调用 mooninteract。CI 会在独立目录解包，用受限 PATH 运行所有样例，并验证预期超时。需要了解兼容性或复现归档时，见[验收包说明](bundle.md)。

在空目录执行以下命令。最后一条预期退出 1，报告应包含第 2 步、`timeout`、`Never printed` 和状态 `failed`。

```sh
curl -fsSL -o mooninteract-linux-x86_64.tar.gz https://github.com/Yjh4899/MoonInteract/releases/download/v0.1.17/mooninteract-linux-x86_64.tar.gz
echo '221ea449b9f455b99bbbf521473261e37fce0e353a187c2350ea799c3d2ae8b3  mooninteract-linux-x86_64.tar.gz' | sha256sum -c -
tar -xzf mooninteract-linux-x86_64.tar.gz
cd mooninteract-linux-x86_64
./mooninteract check examples/setup.json
./mooninteract run examples/setup.json --trace
./mooninteract run examples/timeout.json --trace
```

[发布包验收记录](https://github.com/Yjh4899/MoonInteract/actions/workflows/release_check.yml) 使用公开下载地址和包内示例。可在解包目录执行[十场景 JUnit 命令](bundle.md)，再运行 `python3 /path/to/MoonInteract/scripts/check_release.py`，将路径替换为本地仓库位置。

## GCC 14

Debian 12 上使用 GCC 14.3、glibc 2.36 和 moonc 1.0.0-rc3 时，moonbitlang/async 0.22.4 的 C 文件需要 glibc 的 GNU 扩展声明。若报 posix_spawn_file_actions_addchdir_np 隐式声明，在运行构建或独立示例前，在当前终端执行以下命令。MoonBit 按编译器前缀查找配套的 ar。

```sh
mi_tools=$(mktemp -d)
cat > "$mi_tools/mi-cc" <<'SH'
#!/bin/sh
exec gcc -D_GNU_SOURCE= "$@"
SH
chmod +x "$mi_tools/mi-cc"
ln -s "$(command -v ar)" "$mi_tools/mi-ar"
export MOON_CC="$mi_tools/mi-cc"
```

本配置在上述环境通过了原生构建、23 项测试、初始化向导和 SQLite 场景。设置仅在当前终端生效。

## 在干净环境从源码复现

```sh
moon update
moon check --target native --deny-warn
moon build --target native
moon test --target native
python3 scripts/check_cli.py
```

按 [README 接入示例](../README.md#在-moonbit-项目中使用) 从仓库外运行独立向导。Linux 下可从仓库根目录运行 `python3 scripts/check_lifecycle.py`。在 Ubuntu 上交替运行 24 场正常退出和 24 场超时后，48 个直接子进程均已回收，父进程 48 次文件描述符采样均为 8。不同环境的初始数量可能不同。可在 [Linux 验收工作流](https://github.com/Yjh4899/MoonInteract/actions/workflows/stable_check.yml) 的 check_lifecycle.py 步骤查看采样值。

安装 `pexpect==4.9.0` 后执行 `python3 scripts/check_reference.py`。向导、捕获回填、非法输入重试、静默超时、提前 EOF 和退出码不符共六组对照，按命中候选、结束步骤及结果类型核对。实现取舍和测试边界见[架构说明](architecture.md)。

## 通过同一个入口检查交付范围

| 从仓库根目录运行的命令参数 | 核对结果 |
| --- | --- |
| `run examples/setup.json` | 等到姓名提示才发送输入，选择实际出现的模板分支，匹配含捕获组的最终输出。JSON 中 `ok` 为 `true`，退出码为 0。 |
| `run examples/sqlite.json` | 驱动真实 SQLite Shell 创建表、查询数据并退出。验证查询结果时匹配独立输出行。 |
| `run examples/retry.json` | 输入错误选项后重新等待提示，随后输入正确选项完成会话。 |
| `run examples/timeout.json` | 第 2 步输出 `kind=timeout` 和所等待的提示，退出码为 1。 |

预检可执行 moon run --target native cmd/main -- check examples/setup.json。CI 验证此入口会检查正则和步骤，且始终跳过进程启动。

将表中的参数接在 `moon run --target native cmd/main --` 后面。加上 `--no-output-tail` 时，失败报告的 `output_tail` 为 `null`。

## 申报场景与验证依据

- **初始化向导**。包内 setup 示例核对提示、分支、输出和退出码。[发布包检查脚本](../scripts/check_release.py) 复用相同步骤驱动写文件的向导，在临时目录逐字节比对 project.conf 的两行内容 `name=demo` 和 `template=cli`，包括末尾换行。
- **SQLite Shell**。[SQLite 场景](../examples/sqlite.json) 在内存库中建表、插入、查询，匹配独立结果行以排除 SQL 输入回显，最后用 .quit 退出。
- **输入校验与停顿**。[重试场景](../examples/retry.json) 依次验证非法输入、重新提示和接受有效选项。[超时场景](../examples/timeout.json) 让子进程在发出 Ready 后等待输入，验证第二次等待的失败诊断。
- **会话边界**。[匹配测试](../mooninteract_test.mbt) 覆盖分块读取，[候选测试](../patterns_test.mbt) 覆盖捕获与顺序，[会话测试](../session/session_test.mbt) 覆盖剩余字节、EOF 和退出状态。[CLI 集成测试](../scripts/check_cli.py) 检查整场超时取消后直接子进程已回收，以及诊断输出限制和退出码。

## 一次运行十个验收场景

~~~
MOONINTERACT_TEST_INPUT=demo-fixture moon run --target native cmd/main -- suite examples/setup.json examples/retry.json examples/sqlite.json examples/workdir.json examples/capture.json examples/styled.json examples/private-input.json examples/noisy-startup.json examples/eof.json examples/resize.json
~~~

应返回退出码 0，JSON 中 passed 为 10，failed 和 invalid 为 0。cases 顺序与输入路径一致。加入 examples/timeout.json 后，退出码应为 1，报告仍会包含其余场景的执行结果。输入无法读取或解析的文件时，报告在 invalid 中计数，命令退出码为 2。

需要 CI 报告时，运行下方命令。输出文件使用新路径。GitHub Actions 每次成功跑完验收场景后也会提供 mooninteract-junit 工件。

~~~
MOONINTERACT_TEST_INPUT=demo-fixture moon run --target native cmd/main -- suite --junit mooninteract-junit.xml examples/setup.json examples/retry.json examples/sqlite.json examples/workdir.json examples/capture.json examples/styled.json examples/private-input.json examples/noisy-startup.json examples/eof.json examples/resize.json
~~~

XML 的 tests、failures 和 errors 应分别为 10、0、0。把超时场景和不存在的文件加入列表后，应分别出现 failure 和 error。批量报告保留 JSON 中的失败详情。

## 异常与边界

- 精确提示可跨多个读取块。扫描预算耗尽时，超出预算的字节可以被下一次等待读取。
- 字节正则用 MoonBit 标准库匹配，支持编号捕获。匹配到多个完整候选时按起始位置选定，起始位置相同时按配置顺序。已有完整匹配会在当前读取后立即返回。
- 单步超时覆盖整个提示等待。场景总超时覆盖全部交互和退出等待，CLI 使用 `scenario_timeout` 区分。Linux 集成测试检查被总超时中断的直接子进程已退出并被回收。
- 诊断输出最多保留 512 字节，经 UTF-8 容错转换。PTY 会合并标准输出、标准错误和终端回显。
- 独立模块可用 `moon add Yjh4899/mooninteract` 安装。公开接口和版本号可通过仓库 Release 与 Mooncakes 文档核对。

- 退出阶段先排空有界的终端输出，再校验退出码。端到端测试让子进程输出超过 256 KiB，核对正常退出、退出码不符、超限和隐藏输出尾部四种结果。

- 工作目录场景读取相对场景文件的测试夹具。临时目录集成测试核对文件写入位置、显式变量覆盖父进程值、启用与关闭继承的行为，以及畸形配置的诊断。

- 捕获场景读取程序运行时生成的编号，再原样发送该编号。预检拒绝只在部分候选中定义的变量。Linux CI 还用 Pexpect 独立执行相同场景。

- 带颜色的提示场景对同一 PTY 输出分别使用精确与正则匹配。回归测试检查跨读取的样式码、原始字节位置、未完成序列和其他控制码。

- 私有输入场景从环境变量读取虚拟测试值。回归测试检查缺失和不合法的输入在子进程启动前就失败，并验证变量从子进程环境移除，且终端回显不会出现在 JSON 或 JUnit。

- 长启动日志场景在约 8 KiB 输出后匹配提示。集成测试验证默认 4096 字节上限、步骤参数预检，以及持续收到无关输出时固定的等待期限仍然生效。

- 按键场景在完成一次输入后发送 Ctrl+D，检查程序收到 EOF 后的输出和退出状态。另有原始终端模式测试，检查六种按键的字节序列及是否附带额外换行。

- 尺寸场景让真实子进程先读取 24 行 80 列，再等待窗口变化信号并读出 41 行 132 列。预检会拒绝缺少行列或数值越界的配置。

## 场景格式验证

仓库提供 [JSON Schema](../schema/scenario.schema.json)。Ubuntu CI 用 Schema 与 MoonInteract 的 check 逐个检查仓库示例，并核对两种校验对无效结构的结果。check 额外检查退出步骤位置、正则能否编译和捕获变量的赋值路径。场景文件上限为 1 MiB，读取阶段会拒绝超限文件和无效 UTF-8。

## 复现步骤追踪

在初始化向导后加 --trace，第三步应显示 selected_choice 为 2，五个步骤均通过。超时示例只记录前两步，第二步为 failed。批量运行中无法读取的文件可看到空追踪，之后的文件仍照常执行。

## 性能复现

用 python3 scripts/benchmark.py 执行匹配器基准。GitHub Actions 提供 mooninteract-benchmark 工件，含原始样本和执行环境。详见[基准测试指南](benchmark.md)。
