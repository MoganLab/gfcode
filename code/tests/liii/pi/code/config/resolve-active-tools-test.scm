;; resolve-active-tools
;; 综合默认工具、扩展声明、配置文件和命令行参数，计算实际启用的工具列表。
;;
;; 语法
;; ----
;; (resolve-active-tools parsed-args settings [registry] [tui?] [discovery?])
;; discovery? 为真时将目录、文件及内容搜索加入默认候选，仍遵循用户选择。
;;
;; 参数
;; ----
;; parsed-args : alist
;; parse-pi-args 生成的命令行参数。
;; settings : alist
;; 包含 default-tools 的配置。
;; tui? : 是否正在启动交互式 TUI，默认 #f。仅影响基础工具集合。
;; opt-registry : extension-registry | extension-api | #f
;; 可选扩展注册表；缺省时使用当前或默认注册表。
;;
;; 返回值
;; ----
;; list
;; 去重且保持顺序的工具名列表。

(set! *load-path*
  (append (list "../review" "../web-search" "review" "web-search") *load-path*)
) ;set!

(import (liii check)
  (liii pi ai config settings)
  (liii pi code cli args)
  (liii pi code config)
  (liii pi code core extensions)
) ;import

(check-set-mode! 'report-failed)

;; resolve-active-tools
;; 综合默认工具、扩展声明、配置文件和命令行参数，计算实际启用的工具列表。
;;
;; 语法
;; ----
;; (resolve-active-tools parsed-args settings [registry]) -> list
;;
;; 参数
;; ----
;; parsed-args : alist
;; parse-pi-args 生成的命令行参数。
;; settings : alist
;; 包含 default-tools 的配置。
;; registry : extension-registry | extension-api | #f
;; 可选扩展注册表；缺省时使用当前或默认注册表。
;;
;; 返回值
;; ----
;; list
;; 去重且保持顺序的工具名列表。no-tools 优先返回空列表，exclude-tools 最后执行。
;;
;; 示例
;; ----
;; (resolve-active-tools parsed '((default-tools . ("read" "bash"))))
;; => '("read" "bash")

;; 工具增量配置：delta 基于内置默认 + 扩展 default-active 声明
(let* ((settings-with-delta (pi-settings :default-tools '("+grep" "-write")))
       (args-empty (parse-pi-args '()))
       (args-override (parse-pi-args '("--tools" "read,bash")))
       (api-ws (make-extension-api))
       (_ (pi-load-extension (if (file-exists? "web-search/gfcode/web-search/index.scm")
                               "web-search/gfcode/web-search/index.scm"
                               "../web-search/gfcode/web-search/index.scm"
                             ) ;if
            api-ws
          ) ;pi-load-extension
       ) ;_
       (api-empty (make-extension-api))
      ) ;
  (check (resolve-active-tools args-empty settings-with-delta api-ws)
    =>
    '("read" "bash" "edit" "web_search" "grep")
  ) ;check
  (check (resolve-active-tools args-empty settings-with-delta api-empty)
    =>
    '("read" "bash" "edit" "grep")
  ) ;check
  (check (resolve-active-tools args-override settings-with-delta api-ws)
    =>
    '("read" "bash")
  ) ;check
) ;let*

;; --exclude-tools 排除测试与排除优先
(let ((args-ex (parse-pi-args '("--exclude-tools" "bash,write,edit")))
      (args-both (parse-pi-args '("--tools" "read,bash,edit" "--exclude-tools"
                                  "bash"))
      ) ;args-both
      (args-unknown (parse-pi-args '("--exclude-tools" "foo,bash")))
      (args-spaces (parse-pi-args '("--exclude-tools" " bash , edit ")))
      (settings (pi-settings :default-tools '("read" "bash" "edit" "write")))
     ) ;
  (check (resolve-active-tools args-ex settings) => '("read"))
  (check (resolve-active-tools args-both settings) => '("read" "edit"))
  (check (resolve-active-tools args-unknown settings) => '("read"
                                                           "edit"
                                                           "write"))
  (check (resolve-active-tools args-spaces settings) => '("read" "write"))
) ;let

;; --no-tools 与 --no-builtin-tools 支持与关闭优先
(let ((args-no-tools (parse-pi-args '("--no-tools")))
      (args-no-builtin (parse-pi-args '("--no-builtin-tools")))
      (args-override-tools (parse-pi-args '("--tools" "read,bash" "--no-tools")))
      (args-override-builtin (parse-pi-args '("--tools"
                                              "read,bash"
                                              "--no-builtin-tools"))
      ) ;args-override-builtin
      (args-override-exclude (parse-pi-args '("--exclude-tools"
                                              "bash"
                                              "--no-tools")))
      (args-override-all (parse-pi-args '("--tools" "read,bash"
                                          "--exclude-tools" "bash" "--no-tools"))
      ) ;args-override-all
      (settings (pi-settings :default-tools '("read" "bash" "edit" "write")))
     ) ;
  (check (resolve-active-tools args-no-tools settings) => '())
  (check (resolve-active-tools args-no-builtin settings) => '())
  (check (resolve-active-tools args-override-tools settings) => '())
  (check (resolve-active-tools args-override-builtin settings) => '())
  (check (resolve-active-tools args-override-exclude settings) => '())
  (check (resolve-active-tools args-override-all settings) => '())
) ;let

(let ((reg (make-extension-api)))
  (define (active argv tui?)
    (resolve-active-tools (parse-pi-args argv) #f reg tui?)
  ) ;define
  (check (active '("initial prompt") #t)
    =>
    '("read" "bash" "edit" "write" "questionnaire")
  ) ;check
  (check (active '("-p") #f) => '("read" "bash" "edit" "write"))
  (check (active '("--mode" "json" "--tools" "+questionnaire") #f)
    =>
    '("read" "bash" "edit" "write" "questionnaire")
  ) ;check
  (check (active '("--tools" "questionnaire") #f) => '("questionnaire"))
  (check (active '("--exclude-tools" "questionnaire") #t)
    =>
    '("read" "bash" "edit" "write")
  ) ;check
  (check (active '("--no-tools") #t) => '())
  (check (active '("--tools" "read") #t) => '("read"))
) ;let

(let ((reg (make-extension-api)))
  (define (discovery args settings)
    (resolve-active-tools (parse-pi-args args) settings reg #f #t)
  ) ;define
  (check (discovery '() #f) => '("read" "bash" "edit" "write" "ls" "find" "grep"))
  (check (discovery '("--no-tools") #f) => '())
  (check (discovery '("--tools" "read") #f) => '("read"))
  (check (discovery '("--exclude-tools" "grep,find") #f)
    =>
    '("read" "bash" "edit" "write" "ls")
  ) ;check
  (check (discovery '() (pi-settings :default-tools '("read"))) => '("read"))
  (check (discovery '("--tools" "-ls,-find") #f)
    =>
    '("read" "bash" "edit" "write" "grep")
  ) ;check
  (check (discovery '() (pi-settings :default-tools '("-grep")))
    =>
    '("read" "bash" "edit" "write" "ls" "find")
  ) ;check
) ;let

(check-report)
