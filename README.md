# MoonInteract

MoonInteract 为 MoonBit 开发者提供交互式 CLI 测试能力。测试在伪终端中等到真实提示后再输入响应，适用于初始化向导、REPL 和非法输入恢复流程。

## 初审原型

当前原型提供线性时间的精确字节匹配、保留同批读取的后续输出、单步等待期限、单行发送与退出码断言。需要 MoonBit 工具链与 Linux C 编译器。在仓库根目录运行：

```sh
moon check --target native --deny-warn
moon test --target native
moon run --target native cmd/main
```

演示启动本地 `/bin/sh`，等待名称提示、输入 `MoonBit`，验证问候语和退出码。成功时显示 `PTY smoke test passed`。

## 项目范围

首个正式版本面向 Linux Native，交付 MoonBit 会话 API 和声明式测试 CLI。计划支持精确及正则匹配、多模式分支、超时与取消、退出状态检查、有限的诊断记录及 CI 报告。运行范围限于本地、经授权的可执行程序。完整终端模拟、全屏 TUI 视觉断言、远程运维和其他操作系统的正式支持均在本期范围之外。

设计语义参考 [Pexpect](https://github.com/pexpect/pexpect)（ISC）和 [expectrl](https://github.com/zhiburt/expectrl)（MIT）。原型复用 [moonbit-community/pty](https://mooncakes.io/docs/moonbit-community/pty) 和 [moonbitlang/async](https://mooncakes.io/docs/moonbitlang/async)，代码按 MIT 发布。

## 会话 API

在 Linux Native 中通过 PTY 库的作用域管理子进程，在回调内创建会话并逐步交互。

1. 用 Session::new 绑定已有 PTY。
2. 用 expect 或 expect_within 等待提示。limit 限制本次匹配可以扫描的终端字节数，匹配成功后剩余字节供下一次等待。
3. 用 send_line 提交一行文本。输入由调用方提供，内容中的换行符会被拒绝。
4. 用 assert_exit 核对退出码。先消费预期输出，再等待退出。

每个会话按顺序使用。PTY 的输出合并了标准输出、标准错误和可能出现的输入回显。等待超时或出现读取错误时，已经扫描的前缀可能被消费。再次等待从尚未读取的数据开始。调用方应在 PTY 回调作用域内完成会话。

Ubuntu CI 验证真实 PTY 上的多轮向导、最后一段输出与 EOF、退出码不符、等待超时，再运行快速开始演示。匹配器的纯逻辑也可用 moon test --target wasm-gc 复现。
