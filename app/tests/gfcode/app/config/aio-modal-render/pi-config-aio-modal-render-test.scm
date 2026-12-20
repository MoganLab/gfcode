;; pi-config-aio-modal-render
;; 居中渲染 all-in-one 交互覆盖层。
;;
;; 语法
;; ----
;; (pi-config-aio-modal-render modal width height)
;;
;; 参数
;; ----
;; modal : list
;; 覆盖层状态。
;; width : integer
;; 终端宽度。
;; height : integer
;; 终端高度。
;;
;; 返回值
;; ------
;; list of string
;; 恰好 height 行的渲染帧。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii tui)
  (gfcode app config aio-modal)
  (gfcode app config aio-modal-render)
) ;import

(check-set-mode! 'report-failed)

(let* ((m (pi-config-aio-modal-new-chain))
       (lines (pi-config-aio-modal-render m 100 20))
       (raw (string-join lines "\n"))
       (txt (strip-ansi raw))
      ) ;
  (check (length lines) => 20)
  (check (string-contains? txt "new all-in-one chain") => #t)
  (check (string-contains? txt "id: _") => #t)
  ;; 弹窗边框统一使用品牌蓝（#36B4E5），不再出现旧紫色
  (check (string-contains? raw "38;2;54;180;229") => #t)
  (check (string-contains? raw "38;2;167;152;215") => #f)
  ;; 旧深蓝选中底色不再出现
  (check (string-contains? raw "48;2;33;59;73") => #f)
) ;let*

;; pick-provider 模式：可用项标记 ● 使用品牌绿，选中项使用品牌蓝底
(let* ((m '((mode . pick-provider)
            (chain-id . "fast")
            (targets ("google" "m1" "m2") ("kimi-coding" "m3"))
            (p-idx . 0)
            (m-idx . 0)
            (t-idx . 0))
       ) ;m
       (lines (pi-config-aio-modal-render m 100 20))
       (raw (string-join lines "\n"))
       (txt (strip-ansi raw))
      ) ;
  (check (length lines) => 20)
  (check (string-contains? txt "add slot to fast") => #t)
  ;; 可用项 ● 使用品牌绿
  (check (string-contains? raw "38;2;147;213;11") => #t)
  ;; 选中项使用品牌蓝底
  (check (string-contains? raw "48;2;54;180;229") => #t)
) ;let*

(check-report)
