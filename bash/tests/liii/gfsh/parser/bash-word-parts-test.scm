;; bash->sh-stem
;; 相邻的裸词与引号片段按一个 shell 词解析，保留各片段的展开规则。
;;
;; 语法
;; ----
;; (bash->sh-stem text)
;;
;; 参数
;; ----
;; text : string?
;; 含复合词的 Bash 源码。
;;
;; 返回值
;; ----
;; pair?
;; 相邻字面量合并为字符串，动态片段组成 sh-concat；引号未闭合时抛异常。

(import (scheme base) (liii check) (liii gfsh parser))

(check-set-mode! 'report-failed)

(for-each
  (lambda (opt)
    (check (bash->sh-stem (string-append "git log -1 " opt " HEAD --"))
      =>
      '(git "log" "-1" "--pretty=format:%s" "HEAD" "--")
    ) ;check
  ) ;lambda
  '("--pretty='format:%s'" "--pretty=\"format:%s\"" "--pretty=format:'%s'"
    "--pretty=format:\"%s\"" "--pretty='format:'\"%s\"")
) ;for-each
(check (bash->sh-stem "git log -1 --pretty='tformat:%s'")
  =>
  '(git "log" "-1" "--pretty=tformat:%s")
) ;check
(check (bash->sh-stem "git log --pretty=format:'%h %s'%n HEAD")
  =>
  '(git "log" "--pretty=format:%h %s%n" "HEAD")
) ;check
(check (bash->sh-stem "git log --pretty='format:%h %s%n'")
  =>
  '(git "log" "--pretty=format:%h %s%n")
) ;check
(check (bash->sh-stem "git log --pretty=format:%h %s")
  =>
  '(git "log" "--pretty=format:%h" "%s")
) ;check

(check (bash->sh-stem "ec'ho' abc'def' 'abc'def a\"b\"'c'd")
  =>
  '(echo "abcdef" "abcdef" "abcd")
) ;check
(check (bash->sh-stem "echo --a= \"x\" --a=\"x\"\"y\" a'' \"\" ''\"\"")
  =>
  '(echo "--a=" "x" "--a=xy" "a" "" "")
) ;check
(check (bash->sh-stem "echo --a= >out 'x'")
  =>
  '(sh-out "out" (echo "--a=" "x"))
) ;check
(check (bash->sh-stem "echo 'x'#y # ignored\necho a'|'b|cat")
  =>
  '(sh-seq (echo "x#y") (sh-pipe (echo "a|b") (cat)))
) ;check
(check (bash->sh-stem "[ 'a' = \"b\" ] && test 'a' != \"b\"")
  =>
  '(sh-and ([ "a" "=" "b" "]") (test "a" "!=" "b"))
) ;check

(check (bash->sh-stem "echo --a='$X' --a=\"$X\" --a='$(echo hi)'")
  =>
  '(echo "--a=$X" (sh-concat "--a=" (sh-ref "X")) "--a=$(echo hi)")
) ;check
(check (bash->sh-stem "echo pre'$X'\"$Y\"suffix\\$Z")
  =>
  '(echo (sh-concat "pre$X" (sh-ref "Y") "suffix$Z"))
) ;check
(check (bash->sh-stem "echo a\"$(echo x y)\"b c`date`d")
  =>
  '(echo (sh-concat "a" (sh-cmd (echo "x" "y")) "b")
     (sh-concat "c" (sh-cmd (date)) "d"))
) ;check
(check (bash->sh-stem "echo ~/'a b' 'x'~/y \"~\"/z")
  =>
  '(echo (sh-concat (sh-tilde) "/a b") "x~/y" "~/z")
) ;check

(check (bash->sh-stem "A=x'y'z echo ok") => '(env "A=xyz" "echo" "ok"))
(check (bash->sh-stem "A=x 'echo' ok") => '(env "A=x" "echo" "ok"))
(check (bash->sh-stem "A= 'echo' ok") => '(env "A=" "echo" "ok"))
(check (bash->sh-stem "A='$X' B=\"$Y\" cmd")
  =>
  '(env "A=$X" (sh-concat "B" "=" (sh-ref "Y")) "cmd")
) ;check
(check (bash->sh-stem "export A='~'/x B=pre\"$X\"end")
  =>
  '(sh-seq (sh-set "A" "~/x") (sh-set "B" (sh-concat "pre" (sh-ref "X") "end")))
) ;check
(check (bash->sh-stem "A='$(echo literal)'") => '(sh-set "A" "$(echo literal)"))
(check (bash->sh-stem "echo x > \"$DIR\"/out' file'")
  =>
  '(sh-out (sh-concat (sh-ref "DIR") "/out file") (echo "x"))
) ;check
(check (bash->sh-stem "cat <<< pre'x y'post")
  =>
  '(sh-in (sh-heredoc "prex ypost\n") (cat))
) ;check
(check (bash->sh-stem "for x in a'b' 'c'd; do echo $x; done")
  =>
  '(sh-for "x" (sh-list "ab" "cd") (echo (sh-ref "x")))
) ;check
(check (bash->sh-stem "case a\"b\" in 'a'b) echo yes ;; esac")
  =>
  '(sh-case "ab" ((sh-list "ab") (echo "yes")))
) ;check

(check-report)
