;; make-completion-jobs
;; 自然输入防抖，显式请求跳过防抖；在途结果失效后不能交给编辑器。
;; 语法
;; ----
;; (make-completion-jobs clock launch)
;; 参数
;; ----
;; clock 返回毫秒；launch 接收请求号和快照，返回支持 poll、cancel、close 的控制过程。
;; 返回值
;; ----
;; 调度器处理 request、poll、close；poll 只交付当前请求的结果。
(import (scheme base) (liii check) (gfcode app interactive completion-jobs))
(check-set-mode! 'report-failed)
(let* ((now 0)
       (starts '())
       (ready #f)
       (cancels 0)
       (jobs
         (make-completion-jobs (lambda () now)
           (lambda (id req)
             (set! starts (cons id starts))
             (lambda (op)
               (case op
                ((poll) ready)
                ((cancel) (set! cancels (+ cancels 1)))
                ((close) #t)
               ) ;case
             ) ;lambda
           ) ;lambda
         ) ;make-completion-jobs
       ) ;jobs
      ) ;
  (define (request reason text)
    (jobs 'request `((reason . ,reason) (context at-file 0 ,text 0 0)))
  ) ;define
  (request 'natural "e")
  (set! now 10)
  (request 'natural "ed")
  (set! now 20)
  (jobs 'poll)
  (check starts => '())
  (set! now 30)
  (jobs 'poll)
  (check (length starts) => 1)
  (request 'natural "edi")
  (request 'tab "editor")
  (check cancels => 1)
  (check (length starts) => 1)
  (set! ready '(items stale))
  (check (jobs 'poll) => #f)
  (set! ready #f)
  (jobs 'poll)
  (check (length starts) => 2)
  (set! ready '(items newest))
  (check (jobs 'poll) => (cons (car starts) ready))
  (check (jobs 'poll) => #f)
  (set! ready #f)
  (request 'tab "slow")
  (jobs 'poll)
  (set! now (+ now 5001))
  (check (jobs 'poll) => (list (car starts) 'timeout))
  (check cancels => 2)
  (set! ready '(items late))
  (check (jobs 'poll) => #f)
  (jobs 'close)
  (check (request 'tab "closed") => #f)
) ;let*

(check-report)
