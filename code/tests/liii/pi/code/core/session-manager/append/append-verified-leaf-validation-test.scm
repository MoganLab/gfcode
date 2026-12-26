;; append-session-entry-at-leaf! 校验 verified-leaf? 类型与 leaf 形状
;; verified-leaf? 文档为布尔，但此前接受任意真值：传入 0 或 "false" 会静默跳过
;; 父条目校验；快速路径还跳过 leaf 类型与非空检查，使 42 或 "" 等非法
;; parentId 落盘。修复后 verified-leaf? 非 #t/#f 报 type-error，leaf 必须为
;; #f 或非空字符串（无论是否校验存在性），只跳过昂贵的文件存在性查找。
;;
;; 语法
;; ----
;; (append-session-entry-at-leaf! file leaf make-entry verified-leaf?)
;; 传入非法 verified-leaf? 或非法 leaf，断言抛对应错误且不落盘。
;;
;; 参数
;; ----
;; file : 会话文件路径。leaf : 父条目 id 或 #f。
;; verified-leaf? : 仅接受 #t/#f。
;;
;; 返回值
;; ----
;; 非布尔 verified-leaf? 抛 type-error；42 或 "" 等 leaf 抛 value-error；
;; 合法的 #f/非空字符串 leaf 在 verified-leaf? #t 下仍可正常落盘。

(import (scheme base)
  (liii check)
  (liii path)
  (liii uuid)
  (liii json)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
) ;import
(check-set-mode! 'report-failed)

(define (note id parent ts)
  (pi-session-custom-message-entry id parent ts "plan" "only A" #f)
) ;define

(define (state id parent ts)
  (pi-session-custom-entry id parent ts "plan" "private")
) ;define

;; 构造一个含会话头与一条条目的文件，返回 (file . leaf-id)。

(define (make-session)
  (let* ((file (path-join (path-temp-dir) (uuid4))) (root #f))
    (save-session-header! file "header" "ts" "/project")
    (set! root (append-session-entry-at-leaf! file #f state))
    (cons file root)
  ) ;let*
) ;define

;; 非布尔 verified-leaf? 报 type-error，且不新增条目。
(let ((sess (make-session)))
  (let ((file (car sess)) (root (cdr sess)) (before 2))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (check-catch 'type-error (append-session-entry-at-leaf! file root state 0))
        (check-catch 'type-error
          (append-session-entry-at-leaf! file root state "false")
        ) ;check-catch
        (check-catch 'type-error (append-session-entry-at-leaf! file root state 1))
        ;; 均未落盘。
        (check (length (path-read-lines file)) => before)
      ) ;lambda
      (lambda () (path-unlink file))
    ) ;dynamic-wind
  ) ;let
) ;let

;; 快速路径（verified-leaf? #t）拒绝非法 leaf 形状：42 与 "" 报 value-error。
(let ((sess (make-session)))
  (let ((file (car sess)) (root (cdr sess)) (before 2))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (check-catch 'value-error (append-session-entry-at-leaf! file 42 state #t))
        (check-catch 'value-error (append-session-entry-at-leaf! file "" state #t))
        ;; 均未落盘。
        (check (length (path-read-lines file)) => before)
      ) ;lambda
      (lambda () (path-unlink file))
    ) ;dynamic-wind
  ) ;let
) ;let

;; 校验路径（verified-leaf? #f）同样拒绝非法 leaf 形状。
(let ((sess (make-session)))
  (let ((file (car sess)) (root (cdr sess)) (before 2))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (check-catch 'value-error (append-session-entry-at-leaf! file 42 state #f))
        (check-catch 'value-error (append-session-entry-at-leaf! file "" state #f))
        (check (length (path-read-lines file)) => before)
      ) ;lambda
      (lambda () (path-unlink file))
    ) ;dynamic-wind
  ) ;let
) ;let

;; 合法 leaf（非空字符串或 #f）在 verified-leaf? #t 下正常落盘。
(let ((sess (make-session)))
  (let ((file (car sess)) (root (cdr sess)) (before 2))
    (dynamic-wind (lambda () #t)
      (lambda ()
        (let ((id (append-session-entry-at-leaf! file root state #t)))
          (check (string? id) => #t)
          (check (length (path-read-lines file)) => (+ before 1))
        ) ;let
      ) ;lambda
      (lambda () (path-unlink file))
    ) ;dynamic-wind
  ) ;let
) ;let

(check-report)
