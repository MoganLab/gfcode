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
;; See the License for the specific language governing permissions and limitations
;; under the License.
;;

;; (liii gfsh) 是 gfsh 的 bash domain 入口库，提供 bash 命令文本与
;; sh-stem 结构之间的双向转换。对应 spec.md 第 4 节的映射规则与第 5.4
;; 节的双向转换：
;;   - bash->sh-stem：把 bash 命令文本解析为 sh-stem 结构（正向解析），
;;     实现在 (liii gfsh parser)；
;;   - sh-stem->bash：把 sh-stem 结构逆向生成为 bash 文本，
;;     实现在 (liii gfsh stem)。
;;
;; sh-stem 的执行由独立的 gfsh domain 提供，入口库为 (liii gfsh eval)，
;; 与本 bash domain 不混同。

(define-library (liii gfsh)
  (import (scheme base) (liii gfsh parser) (liii gfsh stem))
  (export bash->sh-stem sh-stem->bash)
) ;define-library
