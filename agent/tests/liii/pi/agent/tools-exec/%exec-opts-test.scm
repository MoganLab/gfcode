;; %exec-opts
;; 组装执行器 opts：timeout、bash 专属的 on-update/check-abort/gfsh、
;; config 透传，以及可选的批次 cwd 快照注入。
;;
;; 语法
;; ----
;; (%exec-opts call args emit timeout opt-config cwd)
;;
;; 参数
;; ----
;; call : list?，工具调用（id/name/arguments alist）。
;; args : list?，preflight 归一化后的参数。
;; emit : (or procedure? #f)，事件派发过程（bash on-update 用）。
;; timeout : real?，工具执行超时时间（秒）。
;; opt-config : (or list? pi-config? #f)，可含 gfsh 等配置。
;; cwd : (or string? #f)，批次 cwd 快照；#f 表示不注入 :cwd，
;;       工具各自取当前目录（串行/inline 回退路径的现状行为）。
;;
;; 返回值
;; ----
;; list?，keyword-value 形式的 opts，以 :timeout 开头。cwd 非 #f 时
;; 末尾追加 :cwd 快照，使并行 runner 的 inline 落盘路径与排队 key
;; 同源（批次中途进程 cwd 变化不错位）。

(import (scheme base) (liii check) (liii list) (liii pi agent tools-exec))

(check-set-mode! 'report-failed)

(define (make-call id name)
  (list (cons 'id id) (cons 'name name) (cons 'arguments '()))
) ;define

;; 1. cwd 为 #f：不注入 :cwd（与第一阶段行为一致）
(let ((opts (%exec-opts (make-call "c1" "write") '() #f 7 '() #f)))
  (check (car opts) => :timeout)
  (check (cadr opts) => 7)
  (check-false (memq :cwd opts))
) ;let

;; 2. cwd 快照注入：opts 末尾携带 :cwd，值为快照字符串
(let* ((opts (%exec-opts (make-call "c1" "write") '() #f 7 '() "/snapshot/dir"))
       (tail (memq :cwd opts))
      ) ;
  (check-true (pair? tail))
  (check (cadr tail) => "/snapshot/dir")
) ;let*

;; 3. bash + gfsh 配置：bash 专属 opts 与 :cwd 共存
(let* ((cfg (list (cons 'gfsh #t)))
       (opts (%exec-opts (make-call "c2" "bash") '() #f 9 cfg "/snap"))
       (tail (memq :cwd opts))
      ) ;
  (check-true (pair? (memq :gfsh? opts)))
  (check-true (pair? (memq :check-abort opts)))
  (check (cadr tail) => "/snap")
) ;let*

(check-report)
