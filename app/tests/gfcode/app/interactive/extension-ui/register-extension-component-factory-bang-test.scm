;; register-extension-component-factory!
;; 在前台会话注册命名组件工厂。
;;
;; 语法
;; ----
;; (register-extension-component-factory! factory)
;;
;; 参数
;; ----
;; factory : extension-component-factory 命名组件工厂记录。
;;
;; 返回值
;; ----
;; 注册完成；同名工厂覆盖旧定义。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

(let ((factory (make-extension-component-factory "reg-test-factory" :make (lambda (a d) 'c))
      ) ;factory
     ) ;
  (register-extension-component-factory! factory)
  ;; 不抛错即完成注册；具体解析在 handle-extension-custom! 测试中验证
  (check-true (extension-component-factory? factory))
) ;let

(check-report)
