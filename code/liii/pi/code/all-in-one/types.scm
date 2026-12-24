;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;
;; All-in-one 元供应商的领域记录聚合入口。
;; 只重导出平铺 record 模块的正式领域接口：
;;   chain-node.scm / chain-def.scm / config.scm 各自承载 record 定义、构造器、
;;   访问器与 JSON 双向转换，types 不再保存任何重复实现。
(define-library (liii pi code all-in-one types)
  (import (scheme base)
    (liii pi code all-in-one chain-node)
    (liii pi code all-in-one chain-def)
    (liii pi code all-in-one config)
  ) ;import

  (export make-chain-node)
  (export chain-node?)
  (export chain-node-provider chain-node-model chain-node-thinking-level)
  (export chain-node->json json->chain-node)

  (export make-chain-def)
  (export chain-def?)
  (export chain-def-id chain-def-name chain-def-nodes)
  (export chain-def->json json->chain-def)

  (export make-all-in-one-cfg)
  (export all-in-one-cfg?)
  (export all-in-one-cfg-continuous? all-in-one-cfg-max-wait-ms
    all-in-one-cfg-retry-interval-ms all-in-one-cfg-probe-timeout-ms
    all-in-one-cfg-chains
  ) ;export
  (export all-in-one-cfg->json json->all-in-one-cfg)
) ;define-library
