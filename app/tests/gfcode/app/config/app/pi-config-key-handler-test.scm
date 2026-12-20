;; pi-config-key-handler
;; 处理配置 TUI 的按键，返回新的光标位置与动作。
;;
;; 语法
;; ----
;; (pi-config-key-handler st cursor active key)
;;
;; 参数
;; ----
;; st : pi-config-state
;; 配置视图模型。
;;
;; cursor : list
;; 当前光标位置。
;;
;; active : integer
;; 激活列编号。
;;
;; key : (or symbol string)
;; 按键事件。
;;
;; 返回值
;; ----
;; list
;; 包含新光标与动作的结果列表。

(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (gfcode app config state)
  (gfcode app config layout)
  (gfcode app config app)
) ;import

(check-set-mode! 'report-failed)

(define FIXTURE
  (if (file-exists? "tools/pi/tests/fixtures/user-config")
    "tools/pi/tests/fixtures/user-config"
    "tests/fixtures/user-config"
  ) ;if
) ;define

(define DIR (string-append FIXTURE "/config-tui"))

(define st (pi-config-state DIR :env '()))

(define providers (pi-config-state-providers st))

(define n (length providers))

;; 1. 模型列向下导航不会被前一个 provider 的模型数夹断
;;    夹具形状：opencode（n-3）模型数多于 ollama（n-4）
(let* ((target-p (list-ref providers (- n 3)))
       (prev-p (list-ref providers (- n 4)))
       (r (pi-config-key-handler st (pi-config-cursor (- n 3) 3) 1 'down))
      ) ;
  (check (cdr (assoc 'model (car r))) => 4)
  (check (cdr (assoc 'provider (car r))) => (- n 3))
  ;; 夹具形状：目标 provider 的模型数多于前一个 provider
  (check (< (length (pi-config-provider-models prev-p))
           (length (pi-config-provider-models target-p))
         ) ;<
    =>
    #t
  ) ;check
) ;let*

;; 2. G 直达目标 provider 的最后一个模型
(let* ((target-p (list-ref providers (- n 3)))
       (r (pi-config-key-handler st (pi-config-cursor (- n 3) 0) 1 "G"))
      ) ;
  (check (cdr (assoc 'model (car r)))
    =>
    (- (length (pi-config-provider-models target-p)) 1)
  ) ;check
) ;let*

;; 3. 1/2 与 shift-tab 切换子标签页
(let* ((c0 (pi-config-cursor 0 0))
       (r1 (pi-config-key-handler st c0 1 "2"))
       (r2 (pi-config-key-handler st (car r1) (cadr r1) 'shift-tab))
       (r3 (pi-config-key-handler st (car r2) (cadr r2) "]"))
       (r4 (pi-config-key-handler st (car r3) (cadr r3) "1"))
      ) ;
  (check (cdr (assoc 'tab (car r1))) => 1)
  (check (cadr r1) => 0)
  (check (cdr (assoc 'tab (car r2))) => 0)
  (check (cdr (assoc 'tab (car r3))) => 1)
  (check (cdr (assoc 'tab (car r4))) => 0)
) ;let*

;; 4. Tab 循环切换标签页：providers -> all-in-one -> providers，焦点重置为第一列
(let* ((c0 (pi-config-cursor 2 1))
       (r1 (pi-config-key-handler st c0 2 'tab))
       (r2 (pi-config-key-handler st (car r1) (cadr r1) 'tab))
       (r3 (pi-config-key-handler st (car r2) (cadr r2) 'tab))
      ) ;
  ;; providers(tab 0) -> all-in-one(tab 1)
  (check (cdr (assoc 'tab (car r1))) => 1)
  (check (cadr r1) => 0)
  ;; all-in-one -> providers
  (check (cdr (assoc 'tab (car r2))) => 0)
  (check (cadr r2) => 0)
  ;; providers -> all-in-one
  (check (cdr (assoc 'tab (car r3))) => 1)
  (check (cadr r3) => 0)
) ;let*

;; 5. Tab 切页保留各页选中的行：providers 下移后切到 all-in-one 再切回，
;;    provider/model 下标不变，仅 active 归 0
(let* ((c0 (pi-config-cursor 1 1))
       (down (pi-config-key-handler st c0 0 'down))
       (p-after (cdr (assoc 'provider (car down))))
       (m-after (cdr (assoc 'model (car down))))
       (to-aio (pi-config-key-handler st (car down) (cadr down) 'tab))
       (back (pi-config-key-handler st (car to-aio) (cadr to-aio) 'tab))
      ) ;
  (check (cdr (assoc 'tab (car to-aio))) => 1)
  (check (cadr to-aio) => 0)
  ;; 切回 providers 后选中行保留
  (check (cdr (assoc 'tab (car back))) => 0)
  (check (cdr (assoc 'provider (car back))) => p-after)
  (check (cdr (assoc 'model (car back))) => m-after)
  (check (cadr back) => 0)
) ;let*

;; 6. Tab 不再切列：active=2 时按 Tab 应切到 all-in-one 并归 0，
;;    而非原地循环 active 0->1->2->0
(let* ((c0 (pi-config-cursor 0 0)) (r0 (pi-config-key-handler st c0 0 'tab)))
  (check (cdr (assoc 'tab (car r0))) => 1)
  (check (cadr r0) => 0)
) ;let*

(check-report)
