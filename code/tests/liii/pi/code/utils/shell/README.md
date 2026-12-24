# (liii pi code utils shell) 模块函数索引

`(liii pi code utils shell)` 提供终端 shell 命令输出与显示文本的安全清理功能，防止二进制垃圾、C0 控制字符、损坏的 UTF-8 字节以及不可信的 ANSI 转义序列导致终端显示错乱、崩溃或终端注入风险。

使用时导入：

```scheme
(import (liii pi code utils shell))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc sanitize-binary-output
gf doc sanitize-display-text
```

## 函数分类索引

### 文本安全清理
- `sanitize-binary-output` - 清理命令输出中的控制字符、特殊标注字符并容错修复非法 UTF-8
- `sanitize-display-text` - 剥除 ANSI 转义序列并清理不可信显示文本中的二进制与控制字符


## 补充说明（源码注释迁移）

- 需删除的字节：C0 控制字符 0-8、11、12、14-31（`\t`=9、`\n`=10、`\r`=13 除外）；U+FFF9..U+FFFB（UTF-8 为 EF BF B9..BB，interlinear annotation，会使宽度计算崩溃）。
- 快速路径：无字节需要删除时直接返回原串避免分配重建（渲染层每帧都会调用，纯文本输出不能付出重建代价）。
- 子进程输出可能含非法 UTF-8 字节（被截断的多字节序列、二进制垃圾），`string->utf8`/`utf8->string` 遇非法字节会抛 value-error 使整段输出丢失；故走字节层（`string->byte-vector`）并用 `utf8-replace-invalid` 把非法序列替换为 U+FFFD（对齐上游 JS TextDecoder 容错行为）。先剥离完整终端控制序列再删除其余控制字符。
- 上游 937538437 的关键防护：strip-ansi 未识别的 ESC+字符也不能只删除 ESC 而把终结字节留给正文；RIS 的 ESC c 即属于这一类。合法 Fe/Fs/Fp/nF 终结字节连同 ESC 一并消费；其他字母只删除裸 ESC 保留普通正文（例如 ESC b）。DEL、C0（保留 `\t \n \r`）；C1 合法 UTF-8 为 C2 80..9F，控制序列先整体剥离其余控制字符删除，不能让其后的文本被当成序列载荷；U+FFF9..U+FFFB interlinear annotation。
- 清理来自模型、用户、工具或文件内容的不可信显示文本。仅用于尚未添加 TUI 自身样式的文本，保留 `\t`、`\n`、`\r`，调用方按需处理。
