;; make-worker-model-restorer
;; 构造 worker 恢复模型过程：同步 effective-cfg box、请求选择通道并通知 UI。
;;
;; 语法
;; ----
;; (make-worker-model-restorer eff-box req-sel-chan parsed event-chan base-cfg)
;;
;; 参数
;; ----
;; eff-box : vector?，effective-cfg 容器，可为 #f。
;; req-sel-chan : chan?，请求选择通道，可为 #f。
;; parsed : alist?，CLI 参数。
;; event-chan : chan?，UI 事件通道。
;; base-cfg : alist，基础请求配置。
;;
;; 返回值
;; ----
;; procedure，签名为 (provider model-id)。调用后 eff-box 中的模型更新为
;; 目标模型（普通模型含凭证与协议同步），req-sel-chan 中旧快照被排空并写入
;; 新选择，event-chan 收到 (model_restored provider model-id)；
;; 选择通道发送失败（如通道已关闭）时不报成功，而是投递
;; (model_restore_failed provider model-id)。
;; 若被排空的快照中含 model_select（尚未被请求消费的显式切换），额外投递一条 extension_command_notice。
;; 若被排空的快照中带有 model_select（尚未被请求消费的显式切换），在 model_restored 后
;; 额外投递 extension_command_notice 提示已恢复原模型；普通快照不提示。

(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (only (liii list) take)
  (liii path)
  (liii pi ai auth)
  (liii pi ai config runtime)
  (gfcode app interactive worker-extension-command)
  (gfcode app interactive worker-model)
) ;import

(check-set-mode! 'report-failed)

(let* ((dir (path->string (path-temp-dir)))
       (ev-chan (make-chan 16))
       (req-chan (make-chan 16))
       (base (list (cons 'config-dir dir)
               '(provider . "stub")
               '(model-id . "A")
               '(thinking-level . "medium")
             ) ;list
       ) ;base
       (eff-box
         (pi-make-effective-cfg-box (pi-cfg-merge base '((provider
                                                           . "all-in-one")
                                                         (model-id . "best")))
         ) ;pi-make-effective-cfg-box
       ) ;eff-box
       (restorer (make-worker-model-restorer eff-box req-chan '() ev-chan base))
      ) ;
  (chan-send! req-chan '("all-in-one" "best" #f #f) 1000)
  (restorer "stub" "A")
  (check (pi-cfg-ref (pi-effective-cfg-ref eff-box) 'model-id) => "A")
  (check (pi-cfg-ref (pi-effective-cfg-ref eff-box) 'provider) => "stub")
  (let ((sel (chan-try-recv! req-chan #f)))
    (check (take sel 2) => '("stub" "A"))
    (check (chan-try-recv! req-chan #f) => #f)
  ) ;let
  (check (chan-try-recv! ev-chan #f) => '(model_restored "stub" "A"))
  (restorer "all-in-one" "best")
  (check (pi-cfg-ref (pi-effective-cfg-ref eff-box) 'provider) => "all-in-one")
  (check (pi-cfg-ref (pi-effective-cfg-ref eff-box) 'model-id) => "best")
) ;let*

(let* ((ev-chan (make-chan 4))
       (restorer (make-worker-model-restorer #f #f '() ev-chan '()))
      ) ;
  (restorer "stub" "A")
  (check (chan-try-recv! ev-chan #f) => '(model_restored "stub" "A"))
) ;let*

;; req-sel-chan 已关闭：发送抛出 value-error，被捕获后判为未送达，
;; 不再投递 model_restored，改投 model_restore_failed
(let* ((dir (path->string (path-temp-dir)))
       (ev-chan (make-chan 16))
       (req-chan (make-chan 16))
       (base (list (cons 'config-dir dir)
               '(provider . "stub")
               '(model-id . "A")
               '(thinking-level . "medium")
             ) ;list
       ) ;base
       (eff-box
         (pi-make-effective-cfg-box (pi-cfg-merge base '((provider
                                                           . "all-in-one")
                                                         (model-id . "best")))
         ) ;pi-make-effective-cfg-box
       ) ;eff-box
       (restorer (make-worker-model-restorer eff-box req-chan '() ev-chan base))
      ) ;
  (chan-close! req-chan)
  (restorer "stub" "A")
  (check (chan-try-recv! ev-chan #f) => '(model_restore_failed "stub" "A"))
  (check (pi-cfg-ref (pi-effective-cfg-ref eff-box) 'model-id) => "A")
) ;let*


(let* ((dir (path->string (path-temp-dir)))
       (ev-chan (make-chan 16))
       (req-chan (make-chan 16))
       (base (list (cons 'config-dir dir)
               '(provider . "stub")
               '(model-id . "A")
               '(thinking-level . "medium")
             ) ;list
       ) ;base
       (restorer (make-worker-model-restorer #f req-chan '() ev-chan base))
      ) ;
  (chan-send! req-chan (list "other" "B" "medium" #f 'model_select) 1000)
  (restorer "stub" "A")
  (check (chan-try-recv! ev-chan #f) => '(model_restored "stub" "A"))
  (let ((notice (chan-try-recv! ev-chan #f)))
    (check (car notice) => 'extension_command_notice)
    (check-true (and (string-contains? (cadr notice) "restored stub/A") #t))
  ) ;let
  (chan-send! req-chan (list "other" "B" "medium" #f) 1000)
  (restorer "stub" "A")
  (check (chan-try-recv! ev-chan #f) => '(model_restored "stub" "A"))
  (check (chan-try-recv! ev-chan #f) => #f)
) ;let*

(check-report)
