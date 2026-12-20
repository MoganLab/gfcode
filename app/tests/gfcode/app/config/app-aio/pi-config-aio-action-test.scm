;; pi-config-aio-action
;; 判定 all-in-one 子标签页按键触发的交互动作。
;;
;; 语法
;; ----
;; (pi-config-aio-action st cursor active key)
;;
;; 参数
;; ----
;; st : pi-config-state
;; 配置视图模型。
;; cursor : list
;; 当前光标。
;; active : integer
;; 激活列。
;; key : (or symbol string)
;; 按键事件。
;;
;; 返回值
;; ------
;; (or symbol pair #f)
;; 'new-chain、(add-slot . chain-id)、'set-default 或 #f。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (gfcode app config state)
  (gfcode app config app-aio)
) ;import

(check-set-mode! 'report-failed)

(define TMP-DIR
  (path-join (path-temp-dir)
    (string-append "pi-cfg-aio-action-" (number->string (getpid)))
  ) ;path-join
) ;define

(when (file-exists? (path->string TMP-DIR))
  (rmtree (path->string TMP-DIR))
) ;when
(path-mkdir TMP-DIR :parents #t :exist-ok #t)
(path-write-text (path->string (path-join TMP-DIR (path "all-in-one.json")))
  "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"fast\",\"name\":\"快速\",\"nodes\":[{\"provider\":\"google\",\"model\":\"gemini-3.8-flash\",\"thinkingLevel\":\"medium\"},{\"provider\":\"minimax-cn\",\"model\":\"MiniMax-M3.1-Flash\",\"thinkingLevel\":\"medium\"},{\"provider\":\"deepseek\",\"model\":\"deepseek-v4-pro\",\"thinkingLevel\":\"high\"}]},{\"id\":\"best\",\"name\":\"高质量\",\"nodes\":[]}]}"
) ;path-write-text

(define st (pi-config-state (path->string TMP-DIR) :env '()))

;; 1. 左列按 a 触发 new-chain；在 + new chain... 处按 enter 触发 new-chain
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 0)) 0 "a")
  =>
  'new-chain
) ;check
(check (pi-config-aio-action st '((tab . 1) (chain . 2) (node . 0)) 0 'enter)
  =>
  'new-chain
) ;check

;; 2. 左列在真实链条处按 enter 触发 set-default
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 0)) 0 'enter)
  =>
  'set-default
) ;check

;; 3. 中列按 a 或在 + add slot... 处按 enter 触发 add-slot
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 0)) 1 "a")
  =>
  '(add-slot . "fast")
) ;check
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 3)) 1 'enter)
  =>
  '(add-slot . "fast")
) ;check

;; 4. 删除链条、删除槽位、调整槽位思考强度
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 0)) 0 "d")
  =>
  '(delete-chain . "fast")
) ;check
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 1)) 1 "d")
  =>
  '(delete-slot "fast" 1)
) ;check
(check
  (car (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 0)) 1 "t"))
  =>
  'edit-thinking
) ;check
(check (pi-config-aio-action st '((tab . 1) (chain . 0) (node . 1)) 1 " ")
  =>
  '(promote-slot "fast" 1)
) ;check

(rmtree (path->string TMP-DIR))

(check-report)
