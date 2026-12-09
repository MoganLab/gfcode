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

;; Windows 上常用 GNU/Unix 命令常由 scoop 安装。裸名命令在 PATH 中
;; 找不到时，除了对齐 bash 报 "command not found" 外，若该命令已知可由
;; scoop 的 main bucket 提供，再附一行安装指引，方便用户一行装好。
;;
;; 设计要点：
;; - 仅 Windows 生效，非 Windows 平台恒返回 #f（这些命令在 Unix 上通常
;;   随系统提供，不存在 scoop）。
;; - 命令→包映射取自 scoop main bucket 的实际 manifest（gawk/file/sed/
;;   grep/gzip/make/diffutils/patch/wget/which/curl/tar/jq/less/ripgrep/
;;   uutils-findutils/uutils-coreutils/trashy），只列实际存在的包，不臆造。
;; - find 有专用提示（resolve.scm 的 sh-find-resolution-message，含
;;   "Windows native find.exe is incompatible" 说明），此处不再覆盖 find，
;;   避免一次 not found 输出两段提示。xargs/locate 同属 uutils-findutils，
;;   仍由本表提示。
;; - 命令名规范化与 resolve.scm 的 canonical-command-name 语义一致：
;;   去路径前缀、折叠大小写、去 Windows 可执行后缀（rm.exe ≡ rm）。
;; - 只对裸名命令提示：含路径分隔符的显式全路径调用尊重调用者意图，
;;   不提示。

(define-library (liii gfsh scoop)
  (import (scheme base) (scheme char) (srfi srfi-1) (liii os) (liii string))
  (export sh-scoop-hint)
  (begin

    ;; 命令名规范化：去路径前缀、折叠大小写、去 Windows 可执行后缀
    ;; （rm.exe 与 rm 等价）。与 resolve.scm 的 canonical-command-name
    ;; 保持一致语义，但本模块独立实现以避免反向依赖 resolve。
    (define (canonical-command-name name)
      (let* ((sep-idx (max (or (string-index-right name #\\) -1)
                        (or (string-index-right name #\/) -1)
                      ) ;max
             ) ;sep-idx
             (base (if (>= sep-idx 0) (substring name (+ sep-idx 1) (string-length name)) name)
             ) ;base
             (lower (string-downcase base))
             (dot (string-index-right lower #\.))
            ) ;
        (if
          (and dot
            (member (substring lower (+ dot 1) (string-length lower))
              '("exe" "cmd" "bat" "com")
            ) ;member
          ) ;and
          (substring lower 0 dot)
          lower
        ) ;if
      ) ;let*
    ) ;define

    ;; 含路径分隔符（或 Windows 盘符前缀）的显式全路径调用尊重调用者
    ;; 意图，不提示。与 lookup.scm 的 path-with-dir? 语义一致。
    (define (path-with-dir? name)
      (or (string-contains? name "/")
        (and (os-windows?)
          (or (string-contains? name "\\")
            (and (> (string-length name) 1) (char=? (string-ref name 1) #\:))
          ) ;or
        ) ;and
      ) ;or
    ) ;define

    ;; 命令 → scoop 包名（main bucket）。find 不在此表：它由
    ;; resolve.scm 的专用提示处理（含 native find.exe 不兼容说明）。
    ;; awk 经 gawk 包安装（shim 同时提供 awk 与 gawk）。
    (define *command->package*
      '(("awk" . "gawk")
        ("gawk" . "gawk")
        ("file" . "file")
        ("sed" . "sed")
        ("grep" . "grep")
        ("egrep" . "grep")
        ("fgrep" . "grep")
        ("gzip" . "gzip")
        ("gunzip" . "gzip")
        ("zcat" . "gzip")
        ("make" . "make")
        ("gmake" . "make")
        ("diff" . "diffutils")
        ("cmp" . "diffutils")
        ("diff3" . "diffutils")
        ("sdiff" . "diffutils")
        ("patch" . "patch")
        ("wget" . "wget")
        ("which" . "which")
        ("curl" . "curl")
        ("tar" . "tar")
        ("jq" . "jq")
        ("less" . "less")
        ("rg" . "ripgrep")
        ("xargs" . "uutils-findutils")
        ("locate" . "uutils-findutils")
        ;; uutils-coreutils 提供的一批核心工具：
        ("cat" . "uutils-coreutils")
        ("cut" . "uutils-coreutils")
        ("head" . "uutils-coreutils")
        ("tail" . "uutils-coreutils")
        ("wc" . "uutils-coreutils")
        ("sort" . "uutils-coreutils")
        ("uniq" . "uutils-coreutils")
        ("tr" . "uutils-coreutils")
        ("tee" . "uutils-coreutils")
        ("cp" . "uutils-coreutils")
        ("mv" . "uutils-coreutils")
        ("rm" . "uutils-coreutils")
        ("ln" . "uutils-coreutils")
        ("ls" . "uutils-coreutils")
        ("dir" . "uutils-coreutils")
        ;; trash：trashy 包提供的系统回收站命令，rm 的安全替代
        ;; （guard 的 block.bash.rm 规则会提示改用 trash）。
        ;; 安装后提供 trash.exe，故映射键为 trash、包名为 trashy。
        ("trash" . "trashy")
        ("date" . "uutils-coreutils")
        ("df" . "uutils-coreutils")
        ("du" . "uutils-coreutils")
        ("env" . "uutils-coreutils")
        ("expr" . "uutils-coreutils")
        ("basename" . "uutils-coreutils")
        ("dirname" . "uutils-coreutils")
        ("mktemp" . "uutils-coreutils")
        ("mkdir" . "uutils-coreutils")
        ("rmdir" . "uutils-coreutils")
        ("touch" . "uutils-coreutils")
        ("expand" . "uutils-coreutils")
        ("unexpand" . "uutils-coreutils")
        ("fold" . "uutils-coreutils")
        ("fmt" . "uutils-coreutils")
        ("nl" . "uutils-coreutils")
        ("comm" . "uutils-coreutils")
        ("csplit" . "uutils-coreutils")
        ("join" . "uutils-coreutils")
        ("shuf" . "uutils-coreutils")
        ("tac" . "uutils-coreutils")
        ("base64" . "uutils-coreutils")
        ("base32" . "uutils-coreutils")
        ("md5sum" . "uutils-coreutils")
        ("sha1sum" . "uutils-coreutils")
        ("sha224sum" . "uutils-coreutils")
        ("sha256sum" . "uutils-coreutils")
        ("sha384sum" . "uutils-coreutils")
        ("sha512sum" . "uutils-coreutils")
        ("b2sum" . "uutils-coreutils")
        ("cksum" . "uutils-coreutils"))
    ) ;define

    ;; 返回该命令的 scoop 安装指引字符串；不可由 scoop 提供则返回 #f。
    ;; 非 Windows 恒返回 #f。find 不在此表（由 resolve.scm 专用提示处理）。
    ;; 显式全路径（含路径分隔符/盘符前缀）的调用不提示，尊重调用者意图。
    (define (sh-scoop-hint head)
      (if (not (os-windows?))
        #f
        (if (and (string? head) (not (path-with-dir? head)))
          (let ((pkg (assoc (canonical-command-name head) *command->package*)))
            (if pkg
              (string-append "gfsh: command not found; try `scoop install main/"
                (cdr pkg)
                "`"
              ) ;string-append
              #f
            ) ;if
          ) ;let
          #f
        ) ;if
      ) ;if
    ) ;define

  ) ;begin
) ;define-library
