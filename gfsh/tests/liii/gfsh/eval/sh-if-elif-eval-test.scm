;; sh-stem-eval
;; 执行含 elif 链的 if 语法：elif 在解析阶段展开为嵌套 sh-if 作为
;; else 分支，执行层按嵌套条件求值，命中分支决定退出码。
;;
;; 语法
;; ----
;; (sh-stem-eval stem)
;;
;; 参数
;; ----
;; stem : pair?
;; 待执行的 sh-stem AST 语法树（这里由 bash->sh-stem 解析 if/elif 得到）。
;;
;; 返回值
;; -----
;; integer?
;; 命中分支的退出码；所有条件不命中且无 else 时返回 0。

(import (scheme base) (liii check) (liii gfsh eval) (liii gfsh parser))
(check-set-mode! 'report-failed)

;; elif 链：解析为嵌套 sh-if 后执行，命中分支决定退出码
(check (sh-stem-eval (bash->sh-stem "if false; then false; elif true; then true; else false; fi")
       ) ;sh-stem-eval
  =>
  0
) ;check
(check (sh-stem-eval (bash->sh-stem "if false; then true; elif false; then true; else false; fi")
       ) ;sh-stem-eval
  =>
  1
) ;check
;; 所有条件不命中且无 else：noop 分支返回 0
(check (sh-stem-eval (bash->sh-stem "if false; then true; elif false; then true; fi"))
  =>
  0
) ;check
;; 多行 elif 链 + 变量比较：命中 elif 分支（原始报错场景）
(check (sh-stem-eval (bash->sh-stem (string-append "animal=\"dog\"\n"
                                      "if [ \"$animal\" = \"cat\" ]; then\n  false\n"
                                      "elif [ \"$animal\" = \"dog\" ]; then\n  true\n"
                                      "elif [ \"$animal\" = \"cow\" ] || [ \"$animal\" = \"bull\" ]; then\n  false\n"
                                      "else\n  false\nfi\n"
                                    ) ;string-append
                     ) ;bash->sh-stem
       ) ;sh-stem-eval
  =>
  0
) ;check

(check-report)
