;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the Apache License, Version 2.0 (the "License");
;; you may not use this file except in compliance with the License.
;; You may obtain a copy of the License at
;;
;; http://www.apache.org/licenses/LICENSE-2.0
;;
;; Unless required by applicable law or agreed to in writing, software
;; distributed under the License is distributed on an "AS IS" BASIS,
;; WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
;; See the License for the specific language governing permissions and
;; limitations under the License.
;;

;; 后台任务落盘与登记（sh-bg 驻留特性 PR-1）。
;;
;; 职责拆分：日志归 shell —— ~/.gf/shell/jobs/<YYYYMMDD>/<id>.log，
;; 是 gfsh 的行为产物，与 agent 无关，裸用 gf sh 同样落这里；
;; 登记归 session —— GF_SESSION_JOBS_FILE 由 gf pi 注入为
;; ~/.gf/agent/jobs/<date>_<session-id>/jobs.json（每个对话唯一），
;; 会话退出只清理本对话登记的进程；无 session 上下文时兜底
;; ~/.gf/shell/jobs/jobs.json，手动清理入口总能找到孤儿。
;;
;; id 优先用子进程 pid（调用方先 spawn 预知 pid 后传入）；缺省时用
;; Unix 秒级时间戳，已存在时追加 jiffy 尾数防碰撞。
;; 登记记录 pid、启动时间戳（防 pid 复用误杀）、argv 与日志路径。
;; HOME/USERPROFILE 缺失或建目录失败时返回 #f，调用方降级为 discard；
;; 登记失败静默返回 #f，不影响后台派生本身。

(define-library (liii gfsh eval bg-log)
  (import (scheme base)
    (scheme file)
    (scheme time)
    (liii os)
    (liii path)
    (liii json)
    (liii string)
    (liii date-time)
  ) ;import
  (export bg-jobs-root bg-alloc-log bg-jobs-file bg-register-job!)
  (begin

    (define (bg-jobs-root)
      (let ((home (if (os-windows?) (getenv "USERPROFILE") (getenv "HOME"))))
        (and home (not (string-null? home)) (path-join home ".gf" "shell" "jobs"))
      ) ;let
    ) ;define

    ;; 分配日志路径并确保日期目录（YYYYMMDD，本地时区）存在；失败返回 #f。
    (define (bg-alloc-log . maybe-id)
      (guard (e (#t #f))
        (let ((root (bg-jobs-root)))
          (and root
            (let* ((day
                     (string-replace (date->iso-8601 (timestamp-date (current-system-timestamp)))
                       "-"
                       ""
                     ) ;string-replace
                   ) ;day
                   (dir (path-join root day))
                   (id
                     (if (pair? maybe-id)
                       (number->string (car maybe-id))
                       (number->string (inexact->exact (floor (current-second))))
                     ) ;if
                   ) ;id
                   (log (path-join dir (string-append id ".log")))
                  ) ;
              (path-mkdir dir :parents #t :exist-ok #t)
              (path->string
                (if (path-exists? log)
                  (path-join dir (string-append id "-" (number->string (current-jiffy)) ".log"))
                  log
                ) ;if
              ) ;path->string
            ) ;let*
          ) ;and
        ) ;let
      ) ;guard
    ) ;define

    ;; 登记表路径：GF_SESSION_JOBS_FILE（gf pi 注入，
    ;; ~/.gf/agent/jobs/<date>_<session-id>/jobs.json，每个对话唯一）优先；
    ;; 退而求 GF_SESSION_DIR 注入目录下的 jobs.json；
    ;; 否则兜底 shell 域根目录；root 不可用时返回 #f。
    (define (bg-jobs-file)
      (let ((sfile (getenv "GF_SESSION_JOBS_FILE")) (sdir (getenv "GF_SESSION_DIR")))
        (cond
         ((and sfile (not (string-null? sfile))) sfile)
         ((and sdir (not (string-null? sdir)))
          (path->string (path-join sdir "jobs.json"))
         ) ;
         (else
           (let ((root (bg-jobs-root)))
             (and root (path->string (path-join root "jobs.json")))
           ) ;let
         ) ;else
        ) ;cond
      ) ;let
    ) ;define

    ;; 读取现有登记表（JSON 数组）；缺失/损坏时视为空表。
    (define (%read-jobs registry)
      (guard (e (#t #()))
        (let ((data (call-with-input-file registry (lambda (p) (read-json p)))))
          (if (vector? data) data #())
        ) ;let
      ) ;guard
    ) ;define

    ;; 追加一条登记：#((pid started argv log cmd) ...)。失败静默（不影响后台派生）。
    ;; cmd 为可读命令名（bash 文本），供退出清理展示；缺省时用 argv 空格连接。
    (define (bg-register-job! pid argv log . maybe-cmd)
      (guard (e (#t #f))
        (let ((registry (bg-jobs-file)))
          (and registry
            (let* ((cmd
                     (if (and (pair? maybe-cmd) (string? (car maybe-cmd)))
                       (car maybe-cmd)
                       (string-join
                         (map (lambda (x) (if (string? x) x (object->string x))) argv)
                         " "
                       ) ;string-join
                     ) ;if
                   ) ;cmd
                   (entry (vector pid
                            (timestamp->iso-8601 (current-system-timestamp))
                            (list->vector argv)
                            log
                            cmd
                          ) ;vector
                   ) ;entry
                   (jobs (vector-append (%read-jobs registry) (vector entry)))
                  ) ;
              (path-mkdir (path-parent (path registry)) :parents #t :exist-ok #t)
              (call-with-output-file registry
                (lambda (p) (write-string (json->string jobs) p))
              ) ;call-with-output-file
              #t
            ) ;let*
          ) ;and
        ) ;let
      ) ;guard
    ) ;define

  ) ;begin
) ;define-library
