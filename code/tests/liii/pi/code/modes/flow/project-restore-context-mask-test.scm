;; project-restore-context-mask
;; 恢复会话时 pending 扩展消息须被遮蔽为 custom，不再以 message 形态进入
;; 模型上下文。遮蔽时用 (liii list) 的 remove 过滤条目字段，移除原 type 再
;; 覆盖为 custom。
;;
;; 回归保护：flow.scm 同时 import (liii list) 与 (only (liii os) putenv)。
;; (liii os) 也导出 remove（1 参数删文件版）；若不收窄 import，flow.scm 内
;; 的 2 参数 remove 会绑到 os 的删文件版，遮蔽路径在运行时抛
;; wrong-number-of-args。本测试在 flow.scm 的导入环境下复现该调用，确保
;; remove 解析到 (liii list) 的列表版。
;;
;; 语法
;; ----
;; (mask entry pending)
;;
;; 参数
;; ----
;; entry : 关联表，会话条目（含 "type" 与 "id" 等字段）
;; pending : 字符串列表，待投递的扩展条目 id
;;
;; 返回值
;; ----
;; 关联表：entry 的 id 在 pending 中时，type 替换为 custom，原 type 字段被
;; 移除；否则原样返回。

(import (scheme base) (liii check) (liii list) (only (liii os) putenv))
(check-set-mode! 'report-failed)

;; 复刻 flow.scm 内 mask 的核心：pending 命中时移除原 type 再前置 custom。

(define (mask entry pending)
  (if
    (member (cdr (or (assoc "id" entry) '(id . #f))) pending)
    (cons '("type" . "custom") (remove (lambda (p) (equal? (car p) "type")) entry))
    entry
  ) ;if
) ;define

;; 命中：custom_message 条目被遮蔽为 custom，原 type 字段移除
(check (mask '(("id" . "m1")
               ("type" . "custom_message")
               ("customType" . "plan-complete"))
         '("m1")
       ) ;mask
  =>
  '(("type" . "custom") ("id" . "m1") ("customType" . "plan-complete"))
) ;check

;; 未命中：原样返回，仍为 message
(check (mask '(("id" . "m2") ("type" . "message")) '("m1"))
  =>
  '(("id" . "m2") ("type" . "message"))
) ;check

;; 缺 id 字段时不命中（与 flow.scm 的 (or ... '(id . #f)) 一致）
(check (mask '(("type" . "custom_message")) '("m1"))
  =>
  '(("type" . "custom_message"))
) ;check

;; remove 为 2 参数列表版：可直接用于过滤，不抛 wrong-number-of-args
(check
  (remove (lambda (p) (equal? (car p) "type"))
    '(("id" . "m1") ("type" . "custom_message"))
  ) ;remove
  =>
  '(("id" . "m1"))
) ;check

(check-report)
