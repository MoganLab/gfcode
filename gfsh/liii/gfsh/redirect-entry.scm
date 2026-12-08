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

;; 重定向作用域栈的单帧条目：登记一个文件目标及其是否已落盘。
;; 用 define-record-type 替代原先 (target . written?) 点对：cdr 当布尔
;; 标志、set-cdr! 改写的语义不直观，record 的具名字段与 mutable 字段
;; 让读写意图清晰，且类型安全（accessor/修改器作用于非条目对象时报
;; type-error，而非对裸 pair 裸用 car/cdr）。
;;
;; 字段语义：
;; - target  ：重定向指向的文件路径（字符串）。opts 中符号目标如 'stdout
;;             /'discard 不进帧，故 target 恒为字符串。
;; - written?：是否已落盘。初值为 truncate?（覆盖写目标在作用域入口已被
;;             截断为空，等价于"已落盘"）；命令实际写入后置 #t（见
;;             redirect-entry-written?-set!），其后同目标改追加模式，
;;             模拟 bash 整组共享同一已打开 fd 的不截断语义。

(define-library (liii gfsh redirect-entry)
  (import (scheme base))
  (export make-redirect-entry redirect-entry? redirect-entry-target
    redirect-entry-written? redirect-entry-written?-set!
  ) ;export
  (begin

    (define-record-type <redirect-entry>
      (make-redirect-entry target written?)
      redirect-entry?
      (target redirect-entry-target)
      (written? redirect-entry-written? redirect-entry-written?-set!)
    ) ;define-record-type

  ) ;begin
) ;define-library
