;; parse-pi-args
;; 验证扩展注册的动态参数定义参与解析。
;;
;; 语法
;; ----
;; (parse-pi-args argv)
;;
;; 参数
;; ----
;; argv : list
;; 不包含可执行文件名称的字符串参数列表。
;;
;; 返回值
;; ----
;; alist
;; 解析后的参数字典。

(import (liii check) (liii pi code cli args) (liii pi code core extensions))

(check-set-mode! 'report-failed)

;; 1. 动态挂载 boolean flag
(let ((reg (make-extension-registry)))
  (register-flag! reg
    (make-extension-flag-def "--my-dry-run" "Dry run flag" :key 'dry-run)
  ) ;register-flag!
  (with-extension-registry reg
    (lambda ()
      ;; 默认值存在
      (check (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '()) reg) 'dry-run)
        =>
        #f
      ) ;check
      ;; 传入 flag 生效
      (check
        (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '("--my-dry-run")) reg)
          'dry-run
        ) ;pi-args-ref
        =>
        #t
      ) ;check
    ) ;lambda
  ) ;with-extension-registry
) ;let

;; 2. 动态挂载带参 option（支持 alias 与 --key=val 形式）
(let ((reg (make-extension-registry)))
  (register-flag! reg
    (make-extension-flag-def "--target-arch"
      "Target architecture"
      :key        'target-arch
      :aliases    '("-a" "--arch")
      :takes-arg? #t
      :default    "x86_64"
    ) ;make-extension-flag-def
  ) ;register-flag!
  (with-extension-registry reg
    (lambda ()
      ;; 默认值
      (check (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '()) reg) 'target-arch)
        =>
        "x86_64"
      ) ;check
      ;; 长选项空格传参
      (check
        (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '("--target-arch"
                                                               "arm64")) reg)
          'target-arch
        ) ;pi-args-ref
        =>
        "arm64"
      ) ;check
      ;; 别名传参
      (check
        (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '("-a" "riscv64")) reg)
          'target-arch
        ) ;pi-args-ref
        =>
        "riscv64"
      ) ;check
      ;; 等号传参
      (check
        (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '("--target-arch=loongarch64")) reg)
          'target-arch
        ) ;pi-args-ref
        =>
        "loongarch64"
      ) ;check
      (check
        (pi-args-ref (pi-apply-unknown-flags! (parse-pi-args '("--arch=mips")) reg)
          'target-arch
        ) ;pi-args-ref
        =>
        "mips"
      ) ;check
    ) ;lambda
  ) ;with-extension-registry
) ;let

;; 3. 动态验证器 validator
(let ((reg (make-extension-registry)))
  (register-flag! reg (make-extension-flag-def "--opt-x" "Option X" :key 'opt-x))
  (register-flag! reg (make-extension-flag-def "--opt-y" "Option Y" :key 'opt-y))
  (register-validator! reg
    (lambda (parsed)
      (when (and (pi-args-ref parsed 'opt-x) (pi-args-ref parsed 'opt-y))
        (error 'pi-arg-error "--opt-x and --opt-y cannot be used together")
      ) ;when
    ) ;lambda
  ) ;register-validator!
  (with-extension-registry reg
    (lambda ()
      (check
        (pi-validate-review-flags (pi-apply-unknown-flags! (parse-pi-args '("--opt-x")) reg)
        ) ;pi-validate-review-flags
        =>
        #t
      ) ;check
      (check-catch 'pi-arg-error
        (pi-validate-review-flags (pi-apply-unknown-flags! (parse-pi-args '("--opt-x"
                                                                            "--opt-y")) reg)
        ) ;pi-validate-review-flags
      ) ;check-catch
    ) ;lambda
  ) ;with-extension-registry
) ;let

(check-report)
