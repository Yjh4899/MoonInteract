# MoonInteract Linux 验收包

此包包含编译好的 x86-64 Linux CLI、场景、Schema 和许可证。运行 CLI 无需安装 MoonBit。构建环境和二进制引用的最高 glibc 符号版本记录在 build-info.json 中。

~~~sh
tar -xzf mooninteract-linux-x86_64.tar.gz
cd mooninteract-linux-x86_64
./mooninteract check examples/setup.json
./mooninteract check examples/setup.json --strict
./mooninteract run examples/setup.json
~~~

完整示例还需要 Python 3 和 sqlite3。下面的命令预期通过十个场景，并写出一个新的 JUnit 文件。

~~~sh
MOONINTERACT_TEST_INPUT=demo-fixture ./mooninteract suite --junit acceptance.xml examples/setup.json examples/retry.json examples/sqlite.json examples/workdir.json examples/capture.json examples/styled.json examples/private-input.json examples/noisy-startup.json examples/eof.json examples/resize.json
~~~

单独运行 examples/timeout.json 会在指定步骤返回超时，退出码为 1。场景中引用的程序会在本机执行，请确认来源可信。

包中包含 MoonInteract 的 MIT 许可证、MoonBit 标准库的许可证和 NOTICE，以及 MoonBit async 与 PTY 包的 Apache-2.0 许可证。查看[源码及完整验收指南](https://github.com/Yjh4899/MoonInteract/blob/main/docs/acceptance.md)。
