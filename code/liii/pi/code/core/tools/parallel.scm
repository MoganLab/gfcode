;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;; Licensed under the MIT License
;;

;; 并行批次的默认执行器：bash 子进程先全部启动，父进程轮询期间运行快工具。
;; 同文件 write/edit 严格按源顺序排队；不同文件不增加人为等待。
(define-library (liii pi code core tools parallel)
  (import (scheme base)
    (scheme time)
    (liii list)
    (liii os)
    (liii pi ai abort)
    (liii pi ai config runtime)
    (liii pi ai tools result)
    (liii pi agent tools-exec)
    (liii pi agent tools-shared)
    (liii pi code core tools read)
    (liii pi code core tools async-bash)
    (liii pi code core tools mutation-queue)
  ) ;import
  (export pi-make-parallel-runner)
  (begin

    (define-record-type <parallel-slot>
      (%make-parallel-slot entry started-at)
      parallel-slot?
      (entry parallel-slot-entry)
      (started-at parallel-slot-started-at)
      (kind parallel-slot-kind %set-parallel-slot-kind!)
      (job parallel-slot-job %set-parallel-slot-job!)
      (timeout parallel-slot-timeout %set-parallel-slot-timeout!)
      (result parallel-slot-result %set-parallel-slot-result!)
      (done? parallel-slot-done? %set-parallel-slot-done!)
    ) ;define-record-type

    (define (make-parallel-slot entry started-at)
      (%make-parallel-slot entry started-at)
    ) ;define

    (define (%duration-ms slot)
      (inexact->exact
        (round
          (* 1000.0
            (/ (- (current-jiffy) (parallel-slot-started-at slot)) (jiffies-per-second))
          ) ;*
        ) ;round
      ) ;inexact->exact
    ) ;define

    (define (%mutation-key name args cwd)
      (and (member name '("write" "edit"))
        (let ((raw-path (pi-arg-ref args "path")))
          (and (string? raw-path) (pi-file-mutation-key raw-path cwd))
        ) ;let
      ) ;and
    ) ;define

    ;; 只接收 ready 条目。blocked/skipped 已由分发层直接落定，绝不执行。
    (define (%prepare-slot entry timeout opt-config cwd queue)
      (let* ((slot (make-parallel-slot entry (current-jiffy)))
             (call (%entry-ref entry 'call))
             (name (%call-name call))
             (args (%entry-ref entry 'args))
             (key (%mutation-key name args cwd))
            ) ;
        (%set-parallel-slot-kind! slot 'pending)
        (cond ((pi-aborted?) #f)
              ((equal? name "bash")
               (%set-parallel-slot-timeout! slot (pi-arg-ref args "timeout" timeout))
               (%start-bash! slot args timeout opt-config cwd)
              ) ;
              (key (%set-parallel-slot-job! slot (pi-file-mutation-acquire! queue key))
                (%set-parallel-slot-kind! slot 'mutation)
              ) ;key
              (else (%set-parallel-slot-kind! slot 'inline))
        ) ;cond
        slot
      ) ;let*
    ) ;define

    (define (%start-bash! slot args timeout opt-config cwd)
      (%set-parallel-slot-kind! slot 'bash)
      (%set-parallel-slot-job! slot
        (catch #t
          (lambda ()
            (let ((job (pi-async-bash-start args timeout cwd (pi-cfg-ref opt-config 'gfsh #f))))
              (when (pair? job)
                (%set-parallel-slot-kind! slot 'immediate)
              ) ;when
              job
            ) ;let
          ) ;lambda
          (lambda (tag . info) (%set-parallel-slot-kind! slot 'failed) #f)
        ) ;catch
      ) ;%set-parallel-slot-job!
    ) ;define

    (define (%finish! slot outcome settle)
      (let ((kind (parallel-slot-kind slot)) (job (parallel-slot-job slot)))
        (dynamic-wind (lambda () #f)
          (lambda ()
            (%set-parallel-slot-result! slot (settle (parallel-slot-entry slot) outcome))
            (%set-parallel-slot-done! slot #t)
          ) ;lambda
          (lambda ()
            (when (eq? kind 'mutation)
              (pi-file-mutation-release! job)
            ) ;when
            (when (eq? kind 'bash)
              (pi-async-bash-close! job)
            ) ;when
          ) ;lambda
        ) ;dynamic-wind
      ) ;let
      #t
    ) ;define

    (define (%bash-update entry emit)
      (let* ((call (%entry-ref entry 'call))
             (id (%call-id call))
             (name (%call-name call))
             (args (%entry-ref entry 'args))
            ) ;
        (lambda (text)
          (when (procedure? emit)
            (emit 'tool_execution_update id name args (pi-tool-result text #f))
          ) ;when
        ) ;lambda
      ) ;let*
    ) ;define

    (define (%poll-bash! slot emit settle)
      (let* ((entry (parallel-slot-entry slot))
             (job (parallel-slot-job slot))
             (outcome (pi-async-bash-poll job (%bash-update entry emit)))
            ) ;
        (if (eq? outcome 'running)
          #f
          (%finish! slot
            (cons (pi-tool-result (cadr outcome) (caddr outcome)) (%duration-ms slot))
            settle
          ) ;%finish!
        ) ;if
      ) ;let*
    ) ;define

    (define (%run-inline! slot timeout opt-config settle cwd)
      (%finish! slot
        (%execute-ready-entry (parallel-slot-entry slot) #f timeout opt-config cwd)
        settle
      ) ;%finish!
    ) ;define

    (define (%step! slot exec emit settle timeout opt-config cwd)
      (cond ((parallel-slot-done? slot) #t)
            ((and (pi-aborted?) (not (eq? (parallel-slot-kind slot) 'bash)))
             (%finish! slot (%aborted-outcome (parallel-slot-entry slot)) settle)
            ) ;
            (else
              (case (parallel-slot-kind slot)
                    ((bash) (%poll-bash! slot emit settle))
                    ((mutation)
                     (if (pi-file-mutation-ready? (parallel-slot-job slot))
                       (%run-inline! slot timeout opt-config settle cwd)
                       #f
                     ) ;if
                    ) ;
                    ((pending)
                     (if (pi-aborted?)
                       (%finish! slot (%aborted-outcome (parallel-slot-entry slot)) settle)
                       #f
                     ) ;if
                    ) ;
                    ((immediate)
                     (%finish! slot
                       (cons (pi-tool-result (cadr (parallel-slot-job slot)) #t) (%duration-ms slot))
                       settle
                     ) ;%finish!
                    ) ;
                    ((failed)
                     (%finish! slot
                       (cons (pi-tool-result "Tool subprocess failed to start" #t) (%duration-ms slot))
                       settle
                     ) ;%finish!
                    ) ;
                    (else
                      (let ((r (exec (parallel-slot-entry slot))))
                        (%finish! slot r settle)
                      ) ;let
                    ) ;else
              ) ;case
            ) ;else
      ) ;cond
    ) ;define

    (define (%drive-slots slots exec emit settle timeout opt-config cwd)
      (let loop
        ((pending slots))
        (when (pair? pending)
          (let loop2
            ((rest pending) (next '()))
            (if (null? rest)
              (let ((next (reverse next)))
                (when (pair? next)
                  (pi-abort-wait 0.01)
                ) ;when
                (loop next)
              ) ;let
              (let ((r (%step! (car rest) exec emit settle timeout opt-config cwd)))
                (loop2 (cdr rest) (if r next (cons (car rest) next)))
              ) ;let
            ) ;if
          ) ;let
        ) ;when
      ) ;let
    ) ;define

    (define (pi-make-parallel-runner opt-config)
      (lambda (entries exec-opts emit settle timeout)
        (let ((cwd (getcwd)) (queue (pi-make-file-mutation-queue)) (slots '()))
          (dynamic-wind (lambda () #f)
            (lambda ()
              (for-each
                (lambda (entry)
                  (set! slots
                    (append slots (list (%prepare-slot entry timeout opt-config cwd queue)))
                  ) ;set!
                ) ;lambda
                entries
              ) ;for-each
              (let ((exec (lambda (entry) (%execute-ready-entry entry #f timeout opt-config cwd))))
                (%drive-slots slots exec emit settle timeout opt-config cwd)
              ) ;let
              (map parallel-slot-result slots)
            ) ;lambda
            (lambda () (for-each %cleanup-slot! slots))
          ) ;dynamic-wind
        ) ;let
      ) ;lambda
    ) ;define

    (define (%cleanup-slot! slot)
      (let ((kind (parallel-slot-kind slot)) (job (parallel-slot-job slot)))
        (when (eq? kind 'bash)
          (pi-async-bash-close! job)
        ) ;when
        (when (eq? kind 'mutation)
          (catch #t (lambda () (pi-file-mutation-release! job)) (lambda args #f))
        ) ;when
      ) ;let
    ) ;define

  ) ;begin
) ;define-library
