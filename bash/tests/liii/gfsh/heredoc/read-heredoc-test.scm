;; read-heredoc
;; 读取 <<MARKER 形式的 here-document。
;;
;; 语法
;; ----
;; (read-heredoc text pos len)
;;
;; 参数
;; ----
;; text : string?
;; 完整源文本。
;; pos : integer?
;; 第一个 '<' 的下标。
;; len : integer?
;; 文本长度。
;;
;; 返回值
;; -----
;; (values token next-pos)
;; token 为 (HEREDOC body)：body 是 marker 后换行起、到独占一行
;; marker 为止的正文（不含 marker 行）；next-pos 是 marker 行之后
;; 的下标。未找到 marker 时正文收至文本末尾。引号包裹的 marker 去掉引号匹配，
;; 正文保持字面量；无引号且正文含 $ 时返回 (HEREDOC body expand)。

(import (scheme base) (liii check) (liii gfsh heredoc))

(check-set-mode! 'report-failed)

(let-values (((tok next-p) (read-heredoc "cat <<EOF\nhello\nEOF\n" 4 20)))
  (check tok => '(HEREDOC "hello\n"))
  (check next-p => 20)
) ;let-values

;; marker 前允许空格；正文多行原样保留
(let-values (((tok next-p) (read-heredoc "cat << END\na\nb\nEND" 4 18)))
  (check tok => '(HEREDOC "a\nb\n"))
  (check next-p => 18)
) ;let-values

;; 未闭合：正文收至文本末尾
(let-values (((tok next-p) (read-heredoc "cat <<EOF\nx" 4 11)))
  (check tok => '(HEREDOC "x"))
  (check next-p => 11)
) ;let-values

(let ((src "<<\"END\"\n  $X ' )\n\nEND\n)"))
  (let-values (((tok next) (read-heredoc src 0 (string-length src))))
    (check tok => '(HEREDOC "  $X ' )\n\n"))
    (check (string-ref src next) => #\))
  ) ;let-values
) ;let

(let ((src "<<END\n$X\nEND"))
  (let-values (((tok next) (read-heredoc src 0 (string-length src))))
    (check tok => '(HEREDOC "$X\n" expand))
    (check next => (string-length src))
  ) ;let-values
) ;let

(check-report)
