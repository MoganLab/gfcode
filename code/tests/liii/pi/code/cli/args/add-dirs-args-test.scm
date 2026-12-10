;; parse-pi-args
;; 额外工作区参数解析：-w 与 --add-dir 可重复传入并累加到 add-dirs。
;;
;; 语法
;; ----
;; (parse-pi-args args) -> alist
;;
;; 参数
;; ----
;; args : list
;; 命令行参数字符串列表。
;;
;; 返回值
;; ------
;; alist
;; 解析结果（add-dirs 累加）。缺少目录值时抛 pi-arg-error。

(import (scheme base) (liii check) (liii pi code cli args))

(check-set-mode! 'report-failed)

;; 1. 默认状态：add-dirs 为空列表
(let ((res (parse-pi-args '())))
  (check (pi-args-ref res 'add-dirs) => '())
) ;let

;; 2. 解析单个 --add-dir 参数
(let ((res (parse-pi-args '("--add-dir" "../lib"))))
  (check (pi-args-ref res 'add-dirs) => '("../lib"))
) ;let

;; 3. 解析短选项 -w
(let ((res (parse-pi-args '("-w" "../lib"))))
  (check (pi-args-ref res 'add-dirs) => '("../lib"))
) ;let

;; 4. -w 与 --add-dir 混合重复累加，保持声明顺序
(let ((res (parse-pi-args '("-w" "../a" "--add-dir" "../b" "-w" "../c"))))
  (check (pi-args-ref res 'add-dirs) => '("../a" "../b" "../c"))
) ;let

;; 5. 缺少目录值时报错
(check-catch 'pi-arg-error (parse-pi-args '("--add-dir")))
(check-catch 'pi-arg-error (parse-pi-args '("-w")))

(check-report)
