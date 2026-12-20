# (gfcode view cli)

`gf view <文件.md>` 只读查看一个 Markdown 文件，不加载 Pi 会话或扩展。`-h` 和 `--help` 显示帮助。

- `main` 处理 `gf view` 命令前缀，根据标准输入和输出是否都连接终端选择显示方式。
- `run-view-cli` 校验路径并读取文件。传入终端时用备用屏阅读，退出后恢复光标和终端；否则一次性输出清理过的 Markdown 原文，不等待按键。
