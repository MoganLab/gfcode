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

(define-library (liii gfsh state)
  (import (scheme base) (scheme char) (liii os) (liii path) (liii string))
  (export sh-home-dir sh-var-set! sh-var-ref sh-expand-arg sh-msys-drive-path?
    sh-msys-suggest sh-msys-error-message sh-msys-mapped-path
    sh-msys-rewrite-command sh-msys-error-target sh-last-status
    sh-set-last-status! sh-tilde-head? sh-expand-command-head sh-tmp-dir
    sh-ensure-tmp! sh-map-windows-path sh-map-windows-path-reducible?
  ) ;export
  (begin

    ;; 平台 home 目录：Windows 原生环境通常没有 HOME，只有 USERPROFILE，
    ;; 这里统一按平台取值（Windows 取 USERPROFILE，其它取 HOME）。
    ;; 未设置或为空时返回 #f，调用方自行报错或降级。
    (define (sh-home-dir)
      (let ((home (getenv (if (os-windows?) "USERPROFILE" "HOME"))))
        (and home (not (string=? home "")) home)
      ) ;let
    ) ;define

    (define (non-empty-env name)
      (let ((value (getenv name)))
        (and (string? value) (not (string=? value "")) value)
      ) ;let
    ) ;define

    ;; Windows 路径别名映射为真实绝对路径，供文件工具与执行层在明确支持
    ;; 路径语义的位置使用（区别于 Guard 权限层专用规范）。仅在 Windows 生效，
    ;; 非 Windows 原样返回。/tmp 与 /tmp/... → sh-ensure-tmp! 补全后 TMP 真实值
    ;; 拼接；/a 与 /a/... → A:/ 与 A:/...（全部 ASCII 字母盘符，大小写不敏感）；
    ;; 其余路径原样返回。不修改原始 AST，仅做字符串转换。
    (define (windows-drive-path? s)
      (and (string? s)
        (>= (string-length s) 2)
        (char=? (string-ref s 0) #\/)
        (char-alphabetic? (string-ref s 1))
        (or (= (string-length s) 2) (char=? (string-ref s 2) #\/))
      ) ;and
    ) ;define

    (define (tmp-prefix? s)
      (let ((lower (string-downcase s)))
        (or (string=? lower "/tmp") (string-starts? lower "/tmp/"))
      ) ;let
    ) ;define

    (define (sh-map-windows-path s)
      (if (not (os-windows?))
        s
        (cond
         ((tmp-prefix? s)
          (sh-ensure-tmp!)
          (string-append (sh-tmp-dir) (substring s 4 (string-length s)))
         ) ;
         ((windows-drive-path? s)
          (string-append (string (char-upcase (string-ref s 1)) #\:)
            (if (> (string-length s) 2) (substring s 2 (string-length s)) "/")
          ) ;string-append
         ) ;
         (else s)
        ) ;cond
      ) ;if
    ) ;define

    ;; 判断路径是否可被 sh-map-windows-path 规范化（/tmp 或单字母盘符），
    ;; 供 MSYS 预检决定是否放行（可规范化的交权限层处理，其余仍提示不支持）。
    (define (sh-map-windows-path-reducible? s)
      (and (string? s) (or (tmp-prefix? s) (windows-drive-path? s)))
    ) ;define

    ;; 平台临时目录：Windows 取 TMP > TEMP > TMPDIR，Linux/macOS 取
    ;; TMPDIR > TEMP > TMP。全部缺失时回退系统临时目录（Unix 即 /tmp）。
    ;; 只读取环境变量，不做初始化；初始化见 sh-ensure-tmp!。
    (define (sh-tmp-dir)
      (let ((names (if (os-windows?) '("TMP" "TEMP" "TMPDIR") '("TMPDIR"
                                                                "TEMP"
                                                                "TMP"))))
        (let loop
          ((rest names))
          (if (null? rest)
            (path->string (path-temp-dir))
            (or (non-empty-env (car rest)) (loop (cdr rest)))
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    ;; Windows 按需补全 TMP：仅在实际需要 TMP 语义时调用（如显式展开
    ;; $TMP、Guard 在 Windows 上把 /tmp 解析为真实临时目录）。若 TMP 未设置
    ;; 或为空，用 sh-tmp-dir 解析出的真实绝对路径 putenv 设置（仅影响当前
    ;; 进程，子进程继承）。Linux/macOS 与 TMP 已设置的情况均不修改环境。
    ;; 返回值：是否执行了补全。
    (define (sh-ensure-tmp!)
      (and (os-windows?) (not (non-empty-env "TMP")) (putenv "TMP" (sh-tmp-dir)))
    ) ;define

    (define *sh-variables* '())

    ;; $? 保存上一条已执行命令的退出码（bash 特殊参数）。
    ;; 全局单值，不做子 shell/命令替换作用域隔离（gfsh 不支持子 shell；
    ;; 命令替换进入时继承外层值，内部命令正常更新，与 bash 可观测行为一致）。
    (define *sh-last-status* 0)

    (define (sh-last-status)
      *sh-last-status*
    ) ;define

    (define (sh-set-last-status! code)
      (set! *sh-last-status* (modulo code 256))
    ) ;define

    (define (var-char? c)
      (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))
    ) ;define

    ;; 变量名必须是合法环境变量名：首字符字母/下划线，后续字母/
    ;; 数字/下划线。非法名（如 BAD=KEY）putenv 跨平台行为未定义。
    (define (valid-var-name? key)
      (and (string? key)
        (> (string-length key) 0)
        (let ((c0 (string-ref key 0)))
          (or (char-alphabetic? c0) (char=? c0 #\_))
        ) ;let
        (let loop
          ((i 1))
          (or (= i (string-length key))
            (and (var-char? (string-ref key i)) (loop (+ i 1)))
          ) ;or
        ) ;let
      ) ;and
    ) ;define

    (define (sh-var-set! key val)
      (unless (valid-var-name? key)
        (error 'value-error
          "gfsh: 非法变量名（需匹配 [A-Za-z_][A-Za-z0-9_]*）"
          key
        ) ;error
      ) ;unless
      (unless (string? val)
        (error 'value-error "gfsh: 变量值必须是字符串" val)
      ) ;unless
      (putenv key val)
      (let ((existing (assoc key *sh-variables*)))
        (if existing
          (set-cdr! existing val)
          (set! *sh-variables* (cons (cons key val) *sh-variables*))
        ) ;if
      ) ;let
    ) ;define

    (define (sh-var-ref key)
      (unless (string? key)
        (error 'value-error "gfsh: 变量名必须是字符串" key)
      ) ;unless
      (cond
        ;; $? 取上一条命令退出码，不走 getenv（环境里无此变量）。
        ((string=? key "?") (number->string *sh-last-status*))
        (else
          (let ((local (assoc key *sh-variables*)))
            (if local
              (cdr local)
              (let ((value (getenv key)))
                (if value
                  value
                  (error 'value-error (string-append "gfsh: " key ": unbound variable") key)
                ) ;if
              ) ;let
            ) ;if
          ) ;let
        ) ;else
      ) ;cond
    ) ;define

    ;; 波浪号展开：~ 在执行阶段按平台取 home 变量，
    ;; 解析阶段只标记为 (sh-tilde) 节点（与 sh-ref 同属展开语义，
    ;; 平台判断集中在执行层，保持 AST 平台无关）。
    ;; home 取值统一走 sh-home-dir；未设置/为空时报可读错误
    ;; （与 sh-ref 的 unbound variable、eval-cd 的 home 未设置一致）。
    (define (expand-tilde)
      (or (sh-home-dir)
        (error 'value-error
          (string-append "gfsh: ~: "
            (if (os-windows?) "USERPROFILE" "HOME")
            " 环境变量未设置"
          ) ;string-append
        ) ;error
      ) ;or
    ) ;define

    ;; 波浪号命令头展开为可执行文件路径：Windows 上统一为原生 \ 分隔。
    ;; 混合分隔符（home 取 USERPROFILE 的 \ + 词面 /rest 的 /）会被
    ;; subprocess 的命令引号逻辑误判（cmd.exe 报“命令语法不正确”），
    ;; 经 path 规范化后与直接写绝对路径的派生行为一致。
    (define (sh-expand-command-head op eval-cmd-proc)
      (let ((expanded (sh-expand-arg op eval-cmd-proc)))
        (if (os-windows?) (path->string (path expanded)) expanded)
      ) ;let
    ) ;define

    ;; 命令头位置的静态路径头：仅含字面串与 sh-tilde/sh-concat，或 sh-path
    ;; 节点（明确路径形态的字面量），不执行命令、不依赖会话变量，可安全经
    ;; sh-expand-arg 展开为路径。执行层各分派点（简单命令/管道/后台）共用
    ;; 此判定；$VAR/$(...) 等其余动态头不命中。
    (define (sh-tilde-head? op)
      (and (pair? op)
        (cond ((eq? (car op) 'sh-tilde) #t)
              ((eq? (car op) 'sh-path) #t)
              ((eq? (car op) 'sh-concat) (tilde-parts? (cdr op)))
              (else #f)
        ) ;cond
      ) ;and
    ) ;define

    (define (tilde-parts? parts)
      (cond ((null? parts) #t)
            ((string? (car parts)) (tilde-parts? (cdr parts)))
            ((and (pair? (car parts))
               (or (eq? (caar parts) 'sh-tilde)
                 (and (eq? (caar parts) 'sh-concat) (tilde-parts? (cdar parts)))
               ) ;or
             ) ;and
             (tilde-parts? (cdr parts))
            ) ;
            (else #f)
      ) ;cond
    ) ;define

    ;; sh-path 节点局部识别：避免跨域导入 (liii gfsh path)（gfsh 运行时
    ;; 不一定加载 bash 域库）。节点形态与 (liii gfsh path) 一致：
    ;; (sh-path <string>)。
    (define (sh-path-node? arg)
      (and (pair? arg)
        (eq? (car arg) 'sh-path)
        (pair? (cdr arg))
        (string? (cadr arg))
      ) ;and
    ) ;define

    (define (sh-path-node-value arg)
      (cadr arg)
    ) ;define

    (define (sh-expand-arg arg eval-cmd-proc)
      (cond ((string? arg) arg)
            ((sh-path-node? arg) (sh-path-node-value arg))
            ((pair? arg)
             (let ((op (car arg)) (args (cdr arg)))
               (case op
                ((sh-ref) (sh-var-ref (car args)))
                ((sh-tilde) (expand-tilde))
                ((sh-concat)
                 (apply string-append (map (lambda (x) (sh-expand-arg x eval-cmd-proc)) args))
                ) ;
                ((sh-cmd) (eval-cmd-proc (car args)))
                ;; 进程替换 <(...) 依赖 OS 的 /dev/fd 或命名管道，
                ;; 自求值模式无法模拟；解析与转回 bash 均支持，
                ;; 仅此执行路径明确报错并提示替代写法。
                ((sh-proc-in)
                 (error 'value-error
                   (string-append "gfsh: 进程替换 <(...) 需在真实 shell 下执行（自求值模式不支持），"
                     "请改写为：先把子命令输出重定向到临时文件，再用文件路径作为参数，"
                     "例如把 'diff <(cmd1) <(cmd2)' 改为 'cmd1 > \"$TMP/a\" && cmd2 > \"$TMP/b\" && diff \"$TMP/a\" \"$TMP/b\"'"
                   ) ;string-append
                 ) ;error
                ) ;
                (else (error "unknown arg expansion node" arg))
               ) ;case
             ) ;let
            ) ;
            (else (error "invalid argument to expand" arg))
      ) ;cond
    ) ;define

    ;; 判定 MSYS/Git Bash 风格盘符映射路径：/c/... 或 /c
    ;; （/ + 单字母 + 可选 /与后续路径）。仅做结构判定，不含平台判断——
    ;; 平台判断由调用方负责，保持函数纯粹便于测试。
    (define (msys-drive-path? target)
      (and (string? target)
        (>= (string-length target) 2)
        (char=? (string-ref target 0) #\/)
        (char-alphabetic? (string-ref target 1))
        (or (= (string-length target) 2) (char=? (string-ref target 2) #\/))
      ) ;and
    ) ;define

    ;; Windows 上以 / 开头的路径均为 MSYS/POSIX 风格：/c/... 是盘符映射
    ;; （chdir 不识别），/tmp/ /usr/... 是虚拟挂载点（无对应 Windows 实体）。
    ;; 两者交给 Windows API 都会出错或误落到 cwd 下相对路径，故一律拦截。
    ;; /dev/null 等空设备由重定向层单独映射，不在此处判断。
    (define (sh-msys-drive-path? target)
      (and (os-windows?)
        (string? target)
        (> (string-length target) 0)
        (char=? (string-ref target 0) #\/)
      ) ;and
    ) ;define

    ;; 常见 MSYS 虚拟挂载点 → 等价 Windows 环境变量。gfsh 不解析挂载表
    ;; （MSYS/FSTAB 路径跨机器不可移植），只对最常见的临时目录给出
    ;; 等价语义建议。其余挂载点（/usr 等）无通用映射，提示使用真实路径。
    (define (msys-mount-suggest target)
      (let ((lower (string-downcase target)))
        (cond
          ;; /tmp 或 /tmp/... → $TMP（Windows 上等价于 %TEMP%）
          ((or (string=? lower "/tmp") (string-starts? lower "/tmp/"))
           (string-append "$TMP" (substring target 4 (string-length target)))
          ) ;
          ;; 其他挂载点（/usr /etc /var 等）无通用 Windows 映射
          (else #f)
        ) ;cond
      ) ;let
    ) ;define

    ;; 针对 MSYS 风格路径给出可读的 Windows 风格建议：
    ;; /c/Users/x → C:/Users/x，/c → C:/，/tmp/x → $TMP/x，
    ;; 其余 / 开头路径 → 提示使用真实 Windows 路径。
    (define (sh-msys-suggest target)
      (cond
       ((msys-drive-path? target)
        (string-append (string (char-upcase (string-ref target 1)) #\:)
          (if (> (string-length target) 2)
            (substring target 2 (string-length target))
            "/"
          ) ;if
        ) ;string-append
       ) ;
       ((msys-mount-suggest target))
       (else "no equivalent Windows path; please use a real Windows path")
      ) ;cond
    ) ;define

    ;; MSYS 风格路径拦截的统一报错文案：内建 cd 与重定向目标共用，
    ;; 仅 ctx（如 "cd"、"redirect target"）随调用点变化。调用方各自
    ;; 决定错误机制：内建用 sh-error-display + 返回码，重定向用 error 抛异常。
    (define (sh-msys-error-message ctx target)
      (string-append "gfsh: "
        ctx
        ": MSYS-style path not supported: \""
        target
        "\"; please use Windows style, e.g. \""
        (sh-msys-suggest target)
        "\""
      ) ;string-append
    ) ;define

    ;; MSYS 目标路径映射为真实 Windows 路径：/tmp/... → 真实临时目录，
    ;; /c/... → C:/...。仅 Windows 生效，不可映射挂载点（/usr 等）返回 #f。
    ;; 供调用点判断能否生成可直接执行的改写命令。
    (define (sh-msys-mapped-path target)
      (and (os-windows?)
        (string? target)
        (sh-msys-drive-path? target)
        (sh-map-windows-path-reducible? target)
        (sh-map-windows-path target)
      ) ;and
    ) ;define

    ;; 生成改写后的完整命令：在原始命令文本中把首个被拦截的 MSYS 目标路径
    ;; 替换为真实 Windows 路径。仅对可映射路径（/tmp、盘符）生效，其余返回 #f。
    ;; 映射结果中的反斜杠统一转为正斜杠，使改写命令保持 bash/Unix 风格可执行。
    ;; cmd-text : string? 原始命令文本（如 gf sh -c 传入的整条 bash 命令）。
    (define (sh-msys-rewrite-command cmd-text target)
      (let* ((mapped (sh-msys-mapped-path target))
             (norm (and mapped (string-replace mapped "\\" "/")))
            ) ;
        (and norm
          (string? cmd-text)
          (string-contains? cmd-text target)
          (string-replace cmd-text target norm 1)
        ) ;and
      ) ;let*
    ) ;define

    ;; 从 MSYS 报错文案中提取被拦截的目标路径。文案格式固定为
    ;; "...MSYS-style path not supported: \"<target>\"; ..."，提取引号内的
    ;; target。无法解析时返回 #f。供顶层 guard 在无法直接拿到 target 时使用
    ;; （s7 symbol-first error 不携带可达 irritants）。
    (define (sh-msys-error-target msg)
      (and (string? msg)
        (let* ((prefix "MSYS-style path not supported: \"")
               (suffix "\";")
               (start (string-position prefix msg))
              ) ;
          (and start
            (let* ((pos (+ start (string-length prefix)))
                   (tail (substring msg pos (string-length msg)))
                   (end (string-position suffix tail))
                  ) ;
              (and end (substring msg pos (+ pos end)))
            ) ;let*
          ) ;and
        ) ;let*
      ) ;and
    ) ;define

  ) ;begin
) ;define-library
