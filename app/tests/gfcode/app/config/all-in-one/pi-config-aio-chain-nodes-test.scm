;; pi-config-aio-chain-nodes
;; 获取链条中的有序节点列表。
;;
;; 语法
;; ----
;; (pi-config-aio-chain-nodes chain)
;;
;; 参数
;; ----
;; chain : list
;; 单条链的 alist。
;;
;; 返回值
;; ------
;; list
;; 节点 alist 列表。

(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii shutil)
  (gfcode app config state)
  (gfcode app config all-in-one)
) ;import

(check-set-mode! 'report-failed)

(define TMP-DIR
  (path-join (path-temp-dir)
    (string-append "pi-cfg-aio-nodes-" (number->string (getpid)))
  ) ;path-join
) ;define

(when (file-exists? (path->string TMP-DIR))
  (rmtree (path->string TMP-DIR))
) ;when
(path-mkdir TMP-DIR :parents #t :exist-ok #t)
(path-write-text (path->string (path-join TMP-DIR (path "all-in-one.json")))
  "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"fast\",\"name\":\"快速\",\"nodes\":[{\"provider\":\"google\",\"model\":\"gemini-3.8-flash\",\"thinkingLevel\":\"medium\"},{\"provider\":\"minimax-cn\",\"model\":\"MiniMax-M3.1-Flash\",\"thinkingLevel\":\"medium\"},{\"provider\":\"deepseek\",\"model\":\"deepseek-v4-pro\",\"thinkingLevel\":\"high\"}]},{\"id\":\"best\",\"name\":\"高质量\",\"nodes\":[]}]}"
) ;path-write-text

(let* ((st (pi-config-state (path->string TMP-DIR) :env '()))
       (aio (pi-config-aio-state st))
       (chains (pi-config-aio-chains aio))
       (nodes (pi-config-aio-chain-nodes (car chains)))
      ) ;
  (check (length nodes) => 3)
  (check (cdr (assoc "index" (car nodes))) => 1)
  (check (cdr (assoc "provider" (car nodes))) => "google")
  (check (cdr (assoc "index" (cadr nodes))) => 2)
) ;let*

(check (pi-config-aio-chain-nodes '()) => '())

(rmtree (path->string TMP-DIR))

(check-report)
