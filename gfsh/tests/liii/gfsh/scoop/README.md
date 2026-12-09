# (liii gfsh scoop) 命令未找到的 scoop 安装指引

Windows 上常用 GNU/Unix 命令常由 [scoop](https://scoop.sh) 的 main bucket
安装。裸名命令在 PATH 中找不到时，gfsh 除对齐 bash 报 `command not found`
外，若该命令已知可由 scoop 提供，再附一行 `scoop install main/<pkg>` 指引，
方便用户一行装好。

使用时导入：

```scheme
(import (liii gfsh scoop))
```

## 常见用法示例

```scheme
;; 示例1：已知可由 scoop 提供的命令返回安装指引（仅 Windows）
(sh-scoop-hint "awk")
;; => "gfsh: command not found; try `scoop install main/gawk`"

;; 示例2：不可由 scoop 提供、或非 Windows，返回 #f
(sh-scoop-hint "gfsh_no_such_cmd_xyz")  ;; => #f
(sh-scoop-hint "awk")                   ;; => #f（非 Windows）

;; 示例3：显式全路径调用不提示，尊重调用者意图
(sh-scoop-hint "/bin/ls")  ;; => #f
(sh-scoop-hint "C:\\scoop\\shims\\awk.exe")  ;; => #f
```

## 设计要点

- 仅 Windows 生效，非 Windows 平台恒返回 #f（这些命令在 Unix 上通常随系统提供）。
- 命令→包映射取自 scoop main bucket 的实际 manifest（gawk/file/sed/grep/
  gzip/make/diffutils/patch/wget/which/curl/tar/jq/less/ripgrep/uutils-findutils/
  uutils-coreutils/trashy），只列实际存在的包，不臆造。
- `find` 不在此表：它由 `(liii gfsh resolve)` 的专用提示
  `sh-find-resolution-message` 处理（含 "Windows native find.exe is
  incompatible" 说明），避免一次 not found 输出两段提示。`xargs`/`locate`
  同属 uutils-findutils，仍由本表提示。
- 命令名规范化与 `resolve.scm` 的 `canonical-command-name` 语义一致：折叠
  大小写、去 Windows 可执行后缀（`rm.exe` ≡ `rm`）。
- 只对裸名命令提示：含路径分隔符或盘符前缀的显式全路径调用不提示。

## 函数分类索引

### 一、安装指引

- `sh-scoop-hint` - 返回命令的 scoop 安装指引字符串，不可提供则返回 #f
