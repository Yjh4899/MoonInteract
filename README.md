# MoonInteract

MoonInteract 用 Linux 伪终端（PTY）测试等待用户输入的命令行程序。用 JSON 描述交互步骤，在 CI 中检查输出和退出码，也可以直接调用 MoonBit 会话库。

**[观看四个终端场景回放](https://yjh4899.github.io/MoonInteract/)** · [下载 Linux x86-64 版](https://github.com/Yjh4899/MoonInteract/releases/tag/v0.1.17) · [Mooncakes 会话库](https://mooncakes.io/docs/Yjh4899/mooninteract@0.1.17)

[![Linux 构建和测试](https://github.com/Yjh4899/MoonInteract/actions/workflows/stable_check.yml/badge.svg)](https://github.com/Yjh4899/MoonInteract/actions/workflows/stable_check.yml) [![发布包复验](https://github.com/Yjh4899/MoonInteract/actions/workflows/release_check.yml/badge.svg)](https://github.com/Yjh4899/MoonInteract/actions/workflows/release_check.yml) [![MIT](https://img.shields.io/badge/license-MIT-22584b)](LICENSE)

在浏览器中逐步查看向导选择模板、SQLite 返回查询结果、非法输入重试和超时定位。每个场景都附有原始 JSON 报告、场景文件和本地复现命令。

[验收复现指南](docs/acceptance.md) · [版本记录](CHANGELOG.md) · [匹配器基准测试](docs/benchmark.md)

Linux x86-64 可以从 [GitHub Release](https://github.com/Yjh4899/MoonInteract/releases/latest) 下载免工具链的验收包。解包后可直接运行 CLI；包中附带示例、Schema、构建环境和依赖许可证。详见[验收包说明](docs/bundle.md)。

## 一分钟运行初始化向导

[向导场景](examples/setup.json) 核对提示、分支、生成消息和退出码。[发布包复验脚本](scripts/check_release.py) 另用相同步骤驱动写文件的向导，逐字节核对配置文件内容。

在 Ubuntu 22.04 x86-64 的空目录中运行。向导会询问项目名和模板，MoonInteract 在第三步选中第二个候选，发送 `cli`，最后检查退出码。

```sh
curl -fsSL -o mooninteract-linux-x86_64.tar.gz https://github.com/Yjh4899/MoonInteract/releases/download/v0.1.17/mooninteract-linux-x86_64.tar.gz
tar -xzf mooninteract-linux-x86_64.tar.gz
cd mooninteract-linux-x86_64
./mooninteract run examples/setup.json
./mooninteract run examples/setup.json --trace
```

第一条运行命令输出 `{"ok":true,"steps":5}`。第二条的第三步包含 `"selected_choice":2`。

在解包目录运行 `./mooninteract run examples/timeout.json --trace` 可查看失败报告。退出码为 1，下面摘录定位问题所需的字段。

```json
{"ok":false,"step":2,"kind":"timeout","expected":["Never printed"]}
```

## 在 MoonBit 项目中使用

在装有 MoonBit 和 C 编译器的 Linux 上，从仓库根目录复制[独立示例](integration/consumer/main.mbt)到临时目录。它从 Mooncakes 引用 v0.1.17，等待名称提示、发送 demo、核对生成结果并断言退出码，成功时打印 `Wizard passed`。

```sh
demo_dir=$(mktemp -d)
cp -R integration/consumer "$demo_dir/wizard"
cd "$demo_dir/wizard"
moon update
moon run --target native .
```

已有项目可直接参考 [moon.mod](integration/consumer/moon.mod) 和 [moon.pkg](integration/consumer/moon.pkg)。[架构与交互时序](docs/architecture.md) 解释提示跨读取、剩余字节保留和超时清理。

## 从源码运行 CLI

需要 moonc 1.0.0-rc3 或更高版本。Ubuntu 22.04 x86-64 构建发布包。Debian 12 搭配 GCC 14 时请先按 [GCC 14 构建说明](docs/acceptance.md#gcc-14) 配置编译器。

在 Linux 上安装 MoonBit 和 C 编译器。完整 CLI 测试还需要 Python 3 和 sqlite3。首次克隆后从仓库根目录执行下列命令，最后一条故意触发超时，预期退出码为 1。

```sh
moon update
moon run --target native cmd/main -- check examples/setup.json
moon run --target native cmd/main -- run examples/setup.json
moon check --target native --deny-warn
moon test --target native
python3 scripts/check_cli.py
moon run --target native cmd/main -- run examples/timeout.json --trace
```

check 指令解析步骤并编译正则，验证时无需启动子进程。setup.json 按提示回答名称和模板，并以 JSON 报告成功。timeout.json 在第 2 步超时，进程退出码为 1。参数或场景文件无效时退出码为 2。每次运行输出一行 JSON，失败报告包含步骤编号、错误类型和消息。等待失败时还可附带最多 512 字节终端输出，经 UTF-8 容错解码。如需省略终端输出，可在场景路径后加上 --no-output-tail。失败步骤和预期提示仍会保留。退出阶段的输出超限用 exit_output_limit 报告，退出码不符用 exit 报告。


### 配置排错

用 `mooninteract check examples/setup.json --strict` 检查字段拼写。严格模式会指出顶层、终端、步骤和候选中的未知字段，例如误写的 `timeout`。默认模式允许附加元数据。场景接受 UTF-8 文件开头的 BOM，`$schema` 如有提供须为字符串。

`check` 可在构建被测程序前运行。程序路径、执行权限和工作目录由运行环境决定。启动失败时 `run` 返回退出码 1、`kind=error` 和 `step=null`。请检查 PATH、场景文件所在目录及 cwd。

提示正则必须消费字节。`^` 和 `a*` 可以匹配空输入，预检会指出所在步骤，退出码为 2。可用 `^Ready` 或 `a+` 表达需要实际读到内容的提示。仅在特定上下文产生的零宽结果由运行时检查，其他有效候选仍可命中。

## 批量执行

在 CI 或评审时，用 suite 一次运行多个场景：

~~~
moon run --target native cmd/main -- suite examples/setup.json examples/retry.json examples/sqlite.json
~~~

按传入顺序运行 1 到 64 个场景。每个场景各自管理 PTY，前一个场景失败时，后续场景仍会执行。最终输出一行 JSON，含 passed、failed、invalid，以及逐项的路径、退出码和报告。全部通过时退出 0，有运行失败时退出 1，存在无效或无法读取的场景时退出 2。在 suite 后加 --no-output-tail 可以省略每项报告里的终端输出。

需要导入 CI 测试结果界面时，在文件列表前加 --junit REPORT.xml。退出码 1 的场景记为 failure，无效文件记为 error。JSON 仍写到标准输出。报告路径必须是新文件，写入失败时 JSON 带有 report_error，进程退出 2。--no-output-tail 同时作用于 JSON 和 XML。

### 查看步骤追踪

使用 run SCENARIO.json --trace 或 suite --trace SCENARIO.json ...。JSON 增加 trace，按实际开始顺序记录步骤编号、操作、结果和已命中的候选编号。编号从 1 开始。整场超时时，正在执行的步骤标记为 interrupted。未开始的步骤不出现在报告中。

追踪只记录元数据。终端输出尾部仍由原有诊断规则和 --no-output-tail 控制。JUnit 的失败详情会保留对应场景的追踪。

## 场景格式

[场景 JSON Schema](schema/scenario.schema.json) 可供编辑器补全和校验字段。场景文件使用 UTF-8，最大 1 MiB。提交前可运行 check，进一步检查步骤顺序、正则编译和捕获变量的使用。

场景包含 `program`、`args` 和 `steps`。项目直接启动指定程序并传递参数。请仅运行自己信任的场景文件。

场景可选配置 cwd、env 和 inherit_env。相对 cwd 从场景文件所在目录解析，省略 cwd 时使用启动 CLI 的目录。env 是显式传给子进程的字符串变量，覆盖同名继承变量。inherit_env 默认为 true，设为 false 时只传入显式配置的变量。examples/workdir.json 展示了如何从场景旁的 fixtures 目录读取文件。


| 操作 | 字段与行为 |
| --- | --- |
| `expect` | 用 `text` 或 `regex` 匹配一个提示。可用 `reply` 在命中后发送一行。 |
| `expect_any` | `choices` 中列出 1 到 32 项提示及各自可选的 `reply`。 |
| send | 发送一行。用 text 提供字面文本，或用 from 引用前一步的捕获变量。 |
| `exit` | 用 `code` 断言退出状态。每个场景都以此步骤结束。可用 output_limit 设置读取退出阶段剩余输出的字节上限，默认 1 MiB。 |

`step_timeout_ms` 默认 1000，`timeout_ms` 默认 10000。前者约束单次提示匹配，后者约束整个场景，包括等待进程退出。两类超时在 JSON 中分别标记为 timeout 与 scenario_timeout。端到端检查覆盖初始化向导、错误输入后的重新询问、超时和无效配置。仓库还提供 SQLite Shell 示例，运行前需安装 `sqlite3`。

单个 expect 或 expect_any 步骤可以配置 timeout_ms 和 scan_limit。前者覆盖该步的默认等待时间，后者指定最多扫描多少原始终端字节（默认 4096，范围 1 到 65536）。整场超时仍覆盖全部步骤。expect_any 的限制写在步骤上，所有候选共用。examples/noisy-startup.json 演示如何等到长启动日志后的提示。

### 在后续步骤使用捕获值

在正则提示中填写 capture，键为变量名，值为 1 到 16 的编号捕获组。后续 send 步骤用 from 指定变量名。下面两步依次读取任务编号，再把原值作为一行发回：

~~~json
{"op":"expect","regex":"Job ID: ([0-9]+);","capture":{"job":1}}
{"op":"send","from":"job"}
~~~

首次使用前，变量必须在所有可能的候选分支中赋值。实际匹配中指定的组没有返回值时，该等待步骤会报告 capture 错误。每个场景有自己的变量，批量执行时互不共享。终端可能回显发送内容，报告可用 --no-output-tail 省略这部分输出。

### 匹配带颜色的提示

把场景的 strip_sgr 设为 true，即可在精确和正则匹配时忽略 ANSI SGR 颜色与样式码。它可处理跨多次读取的 SGR，支持带颜色片段的提示和正则捕获。默认仍按原始字节匹配。终端移动光标、清屏等其他控制序列仍参与匹配，诊断保持原始输入。真实示例见 examples/styled.json。

### 从环境变量发送私有输入

终端回显也会消耗下一步的原始扫描预算。4095 字节的输入加上回显换行可能用尽默认的 4096 字节。测试长输入时可在下一步设置 `"scan_limit":8192`，并为启动日志和实际提示预留空间。输入敏感值时，建议被测程序在显示提示前关闭回显。

在 send 步骤指定 from_env，场景文件只保存变量名。check 验证配置，无需设置该变量。run 和 suite 会在启动被测程序前读取变量并检查它是否为不含 ASCII 控制字符、最多 4095 字节的单行输入。

~~~sh
MOONINTERACT_TEST_INPUT=demo-fixture moon run --target native cmd/main -- run examples/private-input.json
~~~

使用 from_env 的变量只作为终端输入传递。即使场景继承父进程环境，CLI 也会在启动子进程时移除这些变量。凡是使用 from_env 的场景，JSON 和 JUnit 都自动省略终端输出尾部，即使终端回显了输入。请使用受信任的测试程序，并通过 CI 的秘密变量功能注入实际值。

### 发送单个终端按键

send 支持填写 key，可选 enter、tab、escape、backspace、ctrl_c、ctrl_d。按键发送后不追加换行，实际效果取决于子程序的终端模式。例如，在默认 Linux 行模式下，空行处的 Ctrl+D 使 read 返回 EOF。examples/eof.json 用它结束一个逐行读取的程序。

### 配置终端尺寸

场景可用 "terminal": {"rows": 24, "cols": 80} 设置初始尺寸。进程运行中可用 {"op": "resize", "rows": 41, "cols": 132} 调整。rows 与 cols 都是 1 到 65535 的整数。下一步可等待子进程输出，确认它已处理尺寸变化。examples/resize.json 同时检查初始尺寸和窗口变化信号。

## 会话语义

在 `@pty.with_pty` 回调内用 `Session::new` 创建会话。依次调用 `expect`、`expect_within` 或 `expect_any` 等待提示，调用 `send_line` 输入，最后可通过 `assert_exit` 检查退出码。子进程退出前仍可能写入时，使用 Session::finish 排空终端后再校验退出码，并给整个操作设置截止时间。回调负责 PTY 的生命周期。每个会话按顺序调用，支持多个独立 PTY 会话。

精确匹配使用增量前缀表。多个候选全部是精确提示时，每个候选只处理新读取的字节。包含正则时，匹配器在有界窗口内重新评估候选。每次读取后选起始字节最早的完整匹配，起点相同时按声明顺序，保留命中后的字节供后续步骤使用。正则针对字节工作，返回最多 16 个编号捕获槽，拒绝零宽匹配。若提示存在前缀重叠，请为协议选择完整分隔符，因为较短模式可先于更长模式变得完整。失败后已扫描的字节视为已消费。PTY 合并标准输出、标准错误和终端回显。

发布范围为 Linux Native 和本地程序交互。完整终端模拟、全屏 TUI 视觉验证和远程运维属于其他工具的职责。

## 来源与许可证

项目使用 MIT 许可证。交互语义参考 [Pexpect](https://github.com/pexpect/pexpect)（ISC）及 [expectrl](https://docs.rs/expectrl/)（MIT），使用 [moonbit-community/pty](https://mooncakes.io/docs/moonbit-community/pty) 和 [moonbitlang/async](https://mooncakes.io/docs/moonbitlang/async)（Apache-2.0）。正则使用 MoonBit 标准库的字节正则引擎。
