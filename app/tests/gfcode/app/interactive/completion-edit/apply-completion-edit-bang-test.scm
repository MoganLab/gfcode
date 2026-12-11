;; apply-completion-edit!
;; 将计划写回编辑器。
;;
;; 语法
;; ----
;; (apply-completion-edit! editor plan)
;;
;; 参数
;; ----
;; editor : editor? 编辑组件。
;; plan : list? completion-edit-plan 的返回值。
;;
;; 返回值
;; ----
;; #t；由 Goldfish 的单行原子编辑维护光标、粘贴和撤销。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive completion-context)
  (gfcode app interactive completion-edit)
) ;import
(check-set-mode! 'report-failed)
(let* ((ed (make-editor "前行\n请 @\"设\"右侧\n后行" :multiline #t))
       (lines (editor-lines ed))
       (ctx (completion-context lines 1 5 'natural))
      ) ;
  (editor-set-cursor! ed 1 5)
  (apply-completion-edit! ed
    (completion-edit-plan lines 1 5 ctx "设计 文档" #t)
  ) ;apply-completion-edit!
  (check (editor-lines ed)
    =>
    '("前行" "请 @\"设计 文档/\"右侧" "后行")
  ) ;check
  (check (editor-cursor ed) => '(1 10))
  (component-handle-input ed 'ctrl-z)
  (check (editor-lines ed) => lines)
  (check (editor-cursor ed) => '(1 5))
) ;let*

(check-report)
