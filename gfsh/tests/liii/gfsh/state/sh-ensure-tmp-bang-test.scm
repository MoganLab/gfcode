;; sh-ensure-tmp!
;; 仅在实际需要 TMP 语义时调用，Windows 下补全缺失或为空的 TMP；非 Windows
;; 与 TMP 已设置且非空时不修改环境。
;;
;; 语法
;; ----
;; (sh-ensure-tmp!)
;;
;; 参数
;; ----
;; 无参数。
;;
;; 返回值
;; -----
;; boolean?，执行了补全返回 #t，无需补全（非 Windows，或 TMP 已设置且非空）
;; 返回 #f。补全值为 sh-tmp-dir 解析出的真实绝对路径（Windows 取值顺序
;; TMP > TEMP > TMPDIR，最终回退系统临时目录）；putenv 仅影响当前进程，
;; 子进程继承，不修改注册表等永久环境。仅在实际使用 TMP 语义时调用，
;; 不在应用启动或普通临时目录查询中调用。

(import (scheme base) (liii check) (liii os) (liii path) (liii gfsh state))
(check-set-mode! 'report-failed)

(define env-names '("TMP" "TEMP" "TMPDIR"))

(define saved (map (lambda (n) (cons n (getenv n))) env-names))

(define (restore-env!)
  (for-each
    (lambda (entry)
      (if (string? (cdr entry))
        (putenv (car entry) (cdr entry))
        (unsetenv (car entry))
      ) ;if
    ) ;lambda
    saved
  ) ;for-each
) ;define

(define (clear-env!)
  (for-each unsetenv env-names)
) ;define

(when (os-windows?)
  ;; TMP 缺失、TEMP 存在：用 TEMP 补全，返回 #t。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TEMP" "C:/fallback")
      (check-true (sh-ensure-tmp!))
      (check (getenv "TMP") => "C:/fallback")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; TMP 为空字符串：同样补全。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TMP" "")
      (putenv "TEMP" "C:/fallback")
      (check-true (sh-ensure-tmp!))
      (check (getenv "TMP") => "C:/fallback")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; TMP 已设置：不覆盖，返回 #f。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TMP" "D:/existing")
      (putenv "TEMP" "C:/fallback")
      (check-false (sh-ensure-tmp!))
      (check (getenv "TMP") => "D:/existing")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; 全部缺失：回退系统临时目录真实路径。
  (dynamic-wind clear-env!
    (lambda ()
      (check-true (sh-ensure-tmp!))
      (check (getenv "TMP") => (path->string (path-temp-dir)))
      (check-true (path-absolute? (path (getenv "TMP"))))
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; 幂等：第二次调用不再补全，TMP 值不变。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TEMP" "C:/fallback")
      (sh-ensure-tmp!)
      (check-false (sh-ensure-tmp!))
      (check (getenv "TMP") => "C:/fallback")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind

  ;; TMPDIR 也可作为回退来源（TEMP 缺失时）。
  (dynamic-wind clear-env!
    (lambda ()
      (putenv "TMPDIR" "C:/tmpdir-src")
      (check-true (sh-ensure-tmp!))
      (check (getenv "TMP") => "C:/tmpdir-src")
    ) ;lambda
    restore-env!
  ) ;dynamic-wind
) ;when

(unless (os-windows?)
  ;; 非 Windows：不修改环境，返回 #f；TMP 保持未设置。
  (dynamic-wind clear-env!
    (lambda () (check-false (sh-ensure-tmp!)) (check-false (getenv "TMP")))
    restore-env!
  ) ;dynamic-wind
) ;unless

(check-report)
