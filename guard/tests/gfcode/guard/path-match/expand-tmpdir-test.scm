;; expand-tmpdir
;; 规则侧路径的 @tmpdir 记号展开：pathPrefix 以独占段的 "@tmpdir" 开头时，
;; 替换为当前平台临时目录真实绝对路径（Windows 取 TMP > TEMP > TMPDIR，
;; Linux/macOS 取 TMPDIR > TEMP > TMP，均回退系统临时目录），其余原样返回。
;;
;; 语法
;; ----
;; (expand-tmpdir raw) -> string
;;
;; 参数
;; ----
;; raw : string?
;; 规则侧原始路径，可能含 "@tmpdir" 记号。
;;
;; 返回值
;; ----
;; string
;; "@tmpdir" 独占段（@tmpdir 或 @tmpdir/x）展开为 tmpdir-root 拼接余下部分；
;; 记号未独占段（@tmpdirfoo）或无记号时原样返回。

(import (scheme base)
  (liii check)
  (liii os)
  (liii string)
  (liii gfsh state)
  (gfcode guard path-match)
) ;import
(check-set-mode! 'report-failed)

;; 预期 tmpdir-root：与 sh-tmp-dir 取值顺序一致。

;; 无记号：原样返回。
(check (expand-tmpdir "foo/bar") => "foo/bar")
(check (expand-tmpdir "/etc/hosts") => "/etc/hosts")
(check (expand-tmpdir "") => "")

;; 记号独占整段：展开为 tmpdir-root。
(check (expand-tmpdir "@tmpdir") => (sh-tmp-dir))

;; 记号 + 余下路径：tmpdir-root 拼接余下部分。
(check (expand-tmpdir "@tmpdir/x/y")
  =>
  (string-append (sh-tmp-dir) "/x/y")
) ;check

;; 记号未独占段（@tmpdirfoo）：不命中，原样返回。
(check (expand-tmpdir "@tmpdirfoo") => "@tmpdirfoo")
(check (expand-tmpdir "@tmpdirfoo/x") => "@tmpdirfoo/x")

;; 记号大小写不敏感。
(check (string=? (expand-tmpdir "@TMPDIR") (sh-tmp-dir)) => #t)

(check-report)
