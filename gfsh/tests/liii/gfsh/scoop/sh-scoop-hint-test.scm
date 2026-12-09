;; sh-scoop-hint
;; 裸名命令未找到时返回 scoop 安装指引字符串；不可由 scoop 提供
;; 或非 Windows 平台返回 #f。find 不在此表（由 resolve.scm 的专用
;; 提示 sh-find-resolution-message 处理，含 native find.exe 不兼容
;; 说明），避免一次 not found 输出两段提示。
;;
;; 语法
;; ----
;; (sh-scoop-hint head)
;;
;; 参数
;; ----
;; head : string?
;; 命令头（经 symbol->string 转换后的字符串，可为裸名或带 .exe 后缀）。
;;
;; 返回值
;; -----
;; string? 或 #f
;; Windows 上已知可由 scoop main bucket 提供的命令返回形如
;; "gfsh: command not found; try `scoop install main/<pkg>`" 的指引；
;; 其余命令（含 find）与非 Windows 平台返回 #f。

(import (scheme base) (liii check) (liii os) (liii string) (liii gfsh scoop))

(check-set-mode! 'report-failed)

(when (os-windows?)
  ;; gawk 包同时提供 awk 与 gawk 两个 shim
  (check (sh-scoop-hint "awk")
    =>
    "gfsh: command not found; try `scoop install main/gawk`"
  ) ;check
  (check (sh-scoop-hint "gawk")
    =>
    "gfsh: command not found; try `scoop install main/gawk`"
  ) ;check
  ;; 单命令单包
  (check (sh-scoop-hint "file")
    =>
    "gfsh: command not found; try `scoop install main/file`"
  ) ;check
  (check (sh-scoop-hint "sed")
    =>
    "gfsh: command not found; try `scoop install main/sed`"
  ) ;check
  (check (sh-scoop-hint "curl")
    =>
    "gfsh: command not found; try `scoop install main/curl`"
  ) ;check
  (check (sh-scoop-hint "wget")
    =>
    "gfsh: command not found; try `scoop install main/wget`"
  ) ;check
  (check (sh-scoop-hint "which")
    =>
    "gfsh: command not found; try `scoop install main/which`"
  ) ;check
  (check (sh-scoop-hint "rg")
    =>
    "gfsh: command not found; try `scoop install main/ripgrep`"
  ) ;check
  ;; diffutils 包提供 diff/cmp/diff3/sdiff
  (check (sh-scoop-hint "diff")
    =>
    "gfsh: command not found; try `scoop install main/diffutils`"
  ) ;check
  (check (sh-scoop-hint "sdiff")
    =>
    "gfsh: command not found; try `scoop install main/diffutils`"
  ) ;check
  ;; xargs/locate 属 uutils-findutils（find 由专用提示处理，不在此表）
  (check (sh-scoop-hint "xargs")
    =>
    "gfsh: command not found; try `scoop install main/uutils-findutils`"
  ) ;check
  ;; uutils-coreutils 提供的一批核心工具
  (check (sh-scoop-hint "cat")
    =>
    "gfsh: command not found; try `scoop install main/uutils-coreutils`"
  ) ;check
  (check (sh-scoop-hint "sha256sum")
    =>
    "gfsh: command not found; try `scoop install main/uutils-coreutils`"
  ) ;check

  ;; trashy 包提供 trash 命令（rm 的安全替代，guard 会提示改用 trash）
  (check (sh-scoop-hint "trash")
    =>
    "gfsh: command not found; try `scoop install main/trashy`"
  ) ;check

  ;; 大小写与 .exe 后缀归一：RM.exe ≡ rm
  (check (sh-scoop-hint "RM.exe")
    =>
    "gfsh: command not found; try `scoop install main/uutils-coreutils`"
  ) ;check
  (check (sh-scoop-hint "AWK")
    =>
    "gfsh: command not found; try `scoop install main/gawk`"
  ) ;check

  ;; find 不提示（专用提示在 resolve.scm，避免双提示）
  (check (sh-scoop-hint "find") => #f)
  (check (sh-scoop-hint "find.exe") => #f)

  ;; 显式全路径调用不提示（尊重调用者意图）
  (check (sh-scoop-hint "/bin/ls") => #f)
  (check (sh-scoop-hint "C:\\scoop\\shims\\awk.exe") => #f)
  (check (sh-scoop-hint ".\\awk") => #f)

  ;; 非 scoop 提供的命令返回 #f
  (check (sh-scoop-hint "gfsh_no_such_cmd_xyz") => #f)

  ;; 非字符串输入返回 #f（健壮性）
  (check (sh-scoop-hint #f) => #f)
) ;when

;; 非 Windows：恒返回 #f（这些命令在 Unix 上通常随系统提供）
(when (not (os-windows?))
  (check (sh-scoop-hint "awk") => #f)
  (check (sh-scoop-hint "cat") => #f)
) ;when

(check-report)
