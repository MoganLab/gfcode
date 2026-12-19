;; pi-apply-unknown-flags!
;; 扩展加载后，把 parse-pi-args 透传到 unknown-flags 的 (flag . value) 对按
;; registry 的 flag 定义回填到 extensions，并合并扩展默认值。
;;
;; 语法
;; ----
;; (pi-apply-unknown-flags! parsed reg) -> <pi-cli-args>
;;
;; 参数
;; ----
;; parsed : <pi-cli-args>
;; parse-pi-args 的解析结果；unknown-flags 字段存放待回填的 (flag . value) 对。
;; reg : <extension-registry>
;; 已加载的扩展注册表；其 flags 定义决定每个 token 的键、取值与默认值。
;;
;; 返回值
;; ----
;; <pi-cli-args>
;; 回填后的解析结果；匹配扩展 flag 的 token 写入 extensions，未匹配的保留在 unknown-flags。

(import (scheme base)
  (liii check)
  (liii pi code cli args)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

;; 1. boolean flag：无取值回填 #t，默认值合并
(let ((reg (make-extension-registry)))
  (register-flag! reg (make-extension-flag-def "--dry-run" "Dry run" :key 'dry-run))
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '("--dry-run")) reg)))
    (check (pi-args-ref p 'dry-run) => #t)
    (check (pi-args-ref p 'unknown-flags '()) => '())
  ) ;let
  ;; 未传时合并默认值 #f
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '()) reg)))
    (check (pi-args-ref p 'dry-run) => #f)
  ) ;let
) ;let

;; 2. takes-arg option：空格取值、--key=val、alias、默认值
(let ((reg (make-extension-registry)))
  (register-flag! reg
    (make-extension-flag-def "--target-arch" "Target arch"
      :key 'target-arch :aliases '("-a" "--arch")
      :takes-arg? #t :default "x86_64")
  ) ;register-flag!
  ;; 空格取值：parse 阶段把后随 token 一并消费为 (flag . value)
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '("--target-arch" "arm64")) reg)))
    (check (pi-args-ref p 'target-arch) => "arm64")
  ) ;let
  ;; 等号取值
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '("--target-arch=loongarch64")) reg)))
    (check (pi-args-ref p 'target-arch) => "loongarch64")
  ) ;let
  ;; alias 等号取值
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '("--arch=mips")) reg)))
    (check (pi-args-ref p 'target-arch) => "mips")
  ) ;let
  ;; 未传时合并默认值
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '()) reg)))
    (check (pi-args-ref p 'target-arch) => "x86_64")
  ) ;let
) ;let

;; 3. 未匹配 token 保留在 unknown-flags（仍为 (flag . value) 对）
(let ((reg (make-extension-registry)))
  (register-flag! reg (make-extension-flag-def "--known" "Known" :key 'known))
  (let ((p (pi-apply-unknown-flags! (parse-pi-args '("--known" "--unknown-flag")) reg)))
    (check (pi-args-ref p 'known) => #t)
    (check (pi-args-ref p 'unknown-flags '()) => '(("--unknown-flag" . #t)))
  ) ;let
) ;let

;; 4. 后传覆盖先传：同一 key 后出现者胜出
(let ((reg (make-extension-registry)))
  (register-flag! reg
    (make-extension-flag-def "--level" "Level" :key 'level :takes-arg? #t :default "low")
  ) ;register-flag!
  (let ((p (pi-apply-unknown-flags!
             (parse-pi-args '("--level" "mid" "--level" "high")) reg)))
    (check (pi-args-ref p 'level) => "high")
  ) ;let
) ;let

(check-report)
