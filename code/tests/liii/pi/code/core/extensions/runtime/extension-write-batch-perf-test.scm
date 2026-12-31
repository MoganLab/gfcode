;; extension-write 批量追加不重复重读会话文件
;; 验证 bind-extension-runtime 的 extension-write 在批量追加时不会对每条
;; 消息都重读整个会话文件。批量追加 M 条消息到含 N 行历史的会话文件时，
;; 父条目校验只应发生在首条（从文件读取一次），后续条目复用首条返回的新 id
;; 作为父条目，跳过全量重读。
;;
;; 修复前 append-session-entry-at-leaf! 每次追加都 path-read-lines 整个
;; 文件并逐行 string->json 校验父条目存在，复杂度为 O(N*M)。修复后运行时
;; 在首条校验通过后置位 leaf-verified?，后续条目传 verified-leaf? #t 跳过
;; 重读，复杂度降为 O(N+M)。
;;
;; 语法
;; ----
;; (bind-extension-runtime cfg file) 后用 extension-write 连续追加 M 条
;; 消息，测量耗时并断言大历史下的耗时不会随历史长度平方增长。
;;
;; 参数
;; ----
;; cfg : 含 tools 的基础配置，绑定到带 N 行历史的会话文件。
;; file : 预先写入 N 条消息的会话文件。
;;
;; 返回值
;; ----
;; 不返回值；断言批量追加耗时随历史长度线性增长而非平方增长。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii json)
  (liii path)
  (liii shutil)
  (liii uuid)
  (liii date-time)
  (liii pi ai config runtime)
  (liii pi ai message)
  (liii pi code core session-entry)
  (liii pi code core session-manager)
  (liii pi code core extensions)
  (liii pi code core extensions runtime)
) ;import

(check-set-mode! 'report-failed)

;; 预置含 n 对 assistant+toolResult 消息的会话文件，返回活动 leaf id。
;; 每条消息携带 4 KiB 文本以模拟真实工具输出体量。

(define (seed-session file n)
  (save-session-header! file "perf-test" "2026-01-01T00:00:00.000Z" "/project")
  (let ((port (open-output-file file "a")) (leaf #f))
    (define (put msg)
      (let ((id (uuid4)))
        (display (json->string (pi-session-entry->json (pi-session-message-entry id leaf "2026-01-01T00:00:00.000Z" msg)
                               ) ;pi-session-entry->json
                 ) ;json->string
          port
        ) ;display
        (newline port)
        (set! leaf id)
      ) ;let
    ) ;define
    (put (pi-user-message "history"))
    (do ((i 1 (+ i 1)))
      ((> i n))
      (let ((cid (string-append "call" (number->string i))))
        (put
          (pi-assistant-message
            (list (pi-tool-call-block cid "bash" '((command . "echo"))))
            :stop-reason "toolUse"
            :usage       '((input . 100) (output . 50) (total . 150))
          ) ;pi-assistant-message
        ) ;put
        (put
          (pi-tool-result-message cid
            "bash"
            (list (pi-text-block (make-string 4096 #\x)))
            #f
          ) ;pi-tool-result-message
        ) ;put
      ) ;let
    ) ;do
    (close-output-port port)
    leaf
  ) ;let
) ;define

;; 用 extension-write 连续追加 m 条 assistant 消息，返回耗时（毫秒）。
;; 追加期间不应为每条消息重读会话文件（运行时在首条校验后置位 verified）。

(define (bench-append file leaf m)
  (let* ((base (list '(tools "bash") (cons 'active-leaf leaf)))
         (cfg (bind-extension-runtime base file))
         (write (pi-cfg-ref cfg 'extension-write))
         (start (current-monotonic-millis))
         (before-lines (length (path-read-lines file)))
        ) ;
    (do ((i 1 (+ i 1)))
      ((> i m))
      (write
        (lambda (id parent ts)
          (pi-session-message-entry id
            parent
            ts
            (pi-assistant-message (list (pi-text-block (make-string 4096 #\x)))
              :stop-reason "stop"
              :usage       '((input . 1) (output . 1) (total . 2))
            ) ;pi-assistant-message
          ) ;pi-session-message-entry
        ) ;lambda
      ) ;write
    ) ;do
    (let* ((after-lines (length (path-read-lines file)))
           (elapsed (- (current-monotonic-millis) start))
          ) ;
      ;; 全部 m 条都成功落盘
      (check after-lines => (+ before-lines m))
      elapsed
    ) ;let*
  ) ;let*
) ;define

;; 批量追加耗时随历史长度线性增长而非平方增长。
;; 小历史 (n=100) 与大历史 (n=500) 各追加 m=40 条消息，big 是 small 的 5 倍历史。
;; O(N+M) 下 big 耗时与 small 接近；O(N*M) 下 big 耗时约为 small 的 5 倍以上。
;; 宽松阈值：big 耗时不超过 small 的 3 倍即判定为线性关系。
(let* ((dir (path-join (path-temp-dir) (string-append "perf-batch-append-" (uuid4))))
       (small-file
         (path->string (path-join dir (string-append (uuid4) ".jsonl")))
       ) ;small-file
       (big-file
         (path->string (path-join dir (string-append (uuid4) ".jsonl")))
       ) ;big-file
       (m 40)
      ) ;
  (path-mkdir (path dir) :parents #t :exist-ok #t)
  (dynamic-wind (lambda () #t)
    (lambda ()
      (let* ((small-leaf (seed-session small-file 100))
             (big-leaf (seed-session big-file 500))
             (small-ms (bench-append small-file small-leaf m))
             (big-ms (bench-append big-file big-leaf m))
            ) ;
        ;; big 历史是 small 的 5 倍，但耗时不应超过 3 倍
        ;; （修复前 big 耗时约为 small 的 5+ 倍，此断言会失败）
        (check (<= big-ms (* 3 small-ms)) => #t)
      ) ;let*
    ) ;lambda
    (lambda ()
      (when (file-exists? small-file)
        (delete-file small-file)
      ) ;when
      (when (file-exists? big-file)
        (delete-file big-file)
      ) ;when
      (rmtree (path->string dir) #t)
    ) ;lambda
  ) ;dynamic-wind
) ;let*

(check-report)
