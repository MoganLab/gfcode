;; expand-tmpdir
;; 规则侧路径的 @tmpdir 记号展开：pathPrefix 以独占段的 "@tmpdir" 开头时，
;; 替换为当前平台临时目录（TMPDIR > TEMP > TMP，缺省 /tmp），其余原样返回。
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
  (gfcode guard path-match)
) ;import
(check-set-mode! 'report-failed)

;; 预期 tmpdir-root：与实现取值顺序一致（TMPDIR > TEMP > TMP，缺省 /tmp）。

(define (expected-tmpdir-root)
  (let loop
    ((names '("TMPDIR" "TEMP" "TMP")))
    (cond ((null? names) "/tmp")
          (else
            (let ((value (getenv (car names) #f)))
              (if (and (string? value) (not (string-null? value))) value (loop (cdr names)))
            ) ;let
          ) ;else
    ) ;cond
  ) ;let
) ;define

;; 无记号：原样返回。
(check (expand-tmpdir "foo/bar") => "foo/bar")
(check (expand-tmpdir "/etc/hosts") => "/etc/hosts")
(check (expand-tmpdir "") => "")

;; 记号独占整段：展开为 tmpdir-root。
(check (expand-tmpdir "@tmpdir") => (expected-tmpdir-root))

;; 记号 + 余下路径：tmpdir-root 拼接余下部分。
(check (expand-tmpdir "@tmpdir/x/y")
  =>
  (string-append (expected-tmpdir-root) "/x/y")
) ;check

;; 记号未独占段（@tmpdirfoo）：不命中，原样返回。
(check (expand-tmpdir "@tmpdirfoo") => "@tmpdirfoo")
(check (expand-tmpdir "@tmpdirfoo/x") => "@tmpdirfoo/x")

;; 记号大小写不敏感。
(check (string=? (expand-tmpdir "@TMPDIR") (expected-tmpdir-root)) => #t)

(check-report)
