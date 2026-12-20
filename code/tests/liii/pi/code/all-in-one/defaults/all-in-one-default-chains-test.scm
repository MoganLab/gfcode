;; all-in-one-default-chains
;; 获取内置默认 all-in-one 链定义（默认伪模型）列表。
;;
;; 语法
;; ----
;; (all-in-one-default-chains)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; list of <chain-def>
;; 固定两条链：fast（快速）与 best（高质量），默认均不含预置节点，
;; 待用户通过 gf pi config 配置候选模型。
;;
;; 说明
;; ----
;; 默认链是 all-in-one 默认配置的唯一真值源，provider 目录回退、
;; 请求回退、压缩回退与默认配置文件生成都从这里派生，字段与顺序属于
;; 兼容性契约：链 ID、展示名与链顺序逐项断言，改动必须是有意的语义变更。

(import (scheme base)
  (liii check)
  (liii pi code all-in-one defaults)
  (liii pi code all-in-one types)
) ;import

(check-set-mode! 'report-failed)

(let* ((chains (all-in-one-default-chains))
       (fast (car chains))
       (quality (cadr chains))
      ) ;
  (check (length chains) => 2)

  ;; 链 1：快速链，默认不含预置节点，待用户通过 gf pi config 配置
  (check (chain-def-id fast) => "fast")
  (check (chain-def-name fast) => "快速")
  (check (chain-def-nodes fast) => '())

  ;; 链 2：高质量链，默认不含预置节点，待用户通过 gf pi config 配置
  (check (chain-def-id quality) => "best")
  (check (chain-def-name quality) => "高质量")
  (check (chain-def-nodes quality) => '())
) ;let*

(check-report)
