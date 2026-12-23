;; bg-alloc-log
;; 分配后台任务日志路径 ~/.gf/shell/jobs/<YYYYMMDD>/<id>.log 并确保日期目录存在。
;;
;; 语法
;; ----
;; (bg-alloc-log)
;; (bg-alloc-log id)
;;
;; 参数
;; ----
;; id : integer?
;; 日志文件名主键，优先用子进程 pid；缺省用 Unix 秒级时间戳。
;;
;; 返回值
;; ----
;; string：日志文件路径，日期目录（YYYYMMDD，本地时区）已创建；
;; 同名日志已存在时追加 jiffy 尾数防碰撞，不覆盖旧文件；
;; HOME/USERPROFILE 缺失或建目录失败时返回 #f（调用方降级 discard）。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii string)
  (liii tempfile)
  (liii gfsh eval bg-log)
) ;import

(check-set-mode! 'report-failed)

(with-temp-dir
  (lambda (fake-home)
    (let ((old-home (getenv "HOME")) (old-profile (getenv "USERPROFILE")))
      (dynamic-wind (lambda () (putenv "HOME" fake-home) (putenv "USERPROFILE" fake-home))
        (lambda ()
          ;; 指定 id：路径以 <id>.log 结尾，日期目录已创建
          (let ((log (bg-alloc-log 4242)))
            (check (string? log) => #t)
            (check (string-ends? log "4242.log") => #t)
            (check (path-dir? (path-parent (path log))) => #t)
          ) ;let

          ;; 同名日志已存在：追加尾数防碰撞，不覆盖
          (let* ((first (bg-alloc-log 4242))
                 (second
                   (begin
                     (call-with-output-file first (lambda (p) (display "x" p)))
                     (bg-alloc-log 4242)
                   ) ;begin
                 ) ;second
                ) ;
            (check (string=? first second) => #f)
          ) ;let*

          ;; 缺省 id：时间戳派生，仍返回可用路径
          (check (string? (bg-alloc-log)) => #t)

          ;; root 不可用：返回 #f
          (putenv "HOME" "")
          (putenv "USERPROFILE" "")
          (check (bg-alloc-log 1) => #f)
        ) ;lambda
        (lambda ()
          (if old-home (putenv "HOME" old-home) (unsetenv "HOME"))
          (if old-profile (putenv "USERPROFILE" old-profile) (unsetenv "USERPROFILE"))
        ) ;lambda
      ) ;dynamic-wind
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)
