# MoonInteract

MoonInteract 为 MoonBit 开发者提供交互式 CLI 测试能力。测试在伪终端中等到真实提示后再输入响应，适用于初始化向导、REPL 和非法输入恢复流程。

## 初审原型

当前实现包含有界的字节提示匹配器、跨读取边界测试及一次 Linux PTY 交互演示。需要 MoonBit 工具链与 Linux C 编译器。在仓库根目录运行：

```sh
moon check --target native --deny-warn
moon test --target native
moon run --target native cmd/main
```

演示启动本地 `/bin/sh`，等待名称提示、输入 `MoonBit`，验证问候语和退出码。成功时显示 `PTY smoke test passed`。

## 项目范围

首个正式版本面向 Linux Native，交付 MoonBit 会话 API 和声明式测试 CLI。计划支持精确及正则匹配、多模式分支、超时与取消、退出状态检查、有限的诊断记录及 CI 报告。运行范围限于本地、经授权的可执行程序。完整终端模拟、全屏 TUI 视觉断言、远程运维和其他操作系统的正式支持均在本期范围之外。

设计语义参考 [Pexpect](https://github.com/pexpect/pexpect)（ISC）和 [expectrl](https://github.com/zhiburt/expectrl)（MIT）。原型复用 [moonbit-community/pty](https://mooncakes.io/docs/moonbit-community/pty) 和 [moonbitlang/async](https://mooncakes.io/docs/moonbitlang/async)，代码按 MIT 发布。
