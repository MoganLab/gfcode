;; pi-config-render
;; ranger 风格三列纯文本渲染：输入 state、光标与激活列、终端宽高，
;; 输出恰好 height 行、每行可见宽度不超过 width 的字符串列表；
;; 列宽不足时隐藏第三列，任何高度下行数严格守恒。
;;
;; 语法
;; ----
;; (pi-config-render st cursor active width height message)
;;
;; 参数
;; ----
;; st : pi-config-state
;; 配置视图模型。
;; cursor : list
;; 光标 ((provider . i) (model . j))。
;; active : integer
;; 激活列编号 0/1/2。
;; width : integer
;; 终端宽度。
;; height : integer
;; 终端高度。
;; message : string（可选）
;; 提示行消息，空串时显示键位提示。
;;
;; 返回值
;; ------
;; list of string
;; 恰好 height 行的渲染帧。

(import (scheme base)
  (liii check)
  (liii string)
  (liii list)
  (liii os)
  (liii path)
  (liii shutil)
  (liii tui)
  (gfcode app config state)
  (gfcode app config layout)
) ;import

(check-set-mode! 'report-failed)

;; pi-config-render：ranger 风格三列纯文本渲染。
;; 输入 state + 光标/激活列 + 终端宽高，输出恰好 height 行字符串，
;; 每行可见宽度不超过 width；列宽不足时隐藏第三列。

(define FIXTURE
  (if (file-exists? "tools/pi/tests/fixtures/user-config")
    "tools/pi/tests/fixtures/user-config"
    "tests/fixtures/user-config"
  ) ;if
) ;define

(define DIR (string-append FIXTURE "/config-tui"))

(define st (pi-config-state DIR :env '()))

;; all-in-one 子标签页渲染用状态：内置默认链不含预置节点，
;; 这里写入显式节点的 all-in-one.json 以覆盖节点列渲染。

(define AIO-DIR
  (path->string
    (path-join (path-temp-dir)
      (string-append "pi-cfg-render-aio-" (number->string (getpid)))
    ) ;path-join
  ) ;path->string
) ;define
(when (file-exists? AIO-DIR)
  (rmtree AIO-DIR #t)
) ;when
(path-mkdir (path AIO-DIR) :parents #t :exist-ok #t)
(path-write-text (path->string (path-join (path AIO-DIR) (path "all-in-one.json")))
  "{\"provider\":\"all-in-one\",\"chains\":[{\"id\":\"fast\",\"name\":\"快速\",\"nodes\":[{\"provider\":\"google\",\"model\":\"gemini-3.8-flash\",\"thinkingLevel\":\"medium\"},{\"provider\":\"minimax-cn\",\"model\":\"MiniMax-M3.1-Flash\",\"thinkingLevel\":\"medium\"},{\"provider\":\"deepseek\",\"model\":\"deepseek-v4-pro\",\"thinkingLevel\":\"high\"}]},{\"id\":\"best\",\"name\":\"高质量\",\"nodes\":[]}]}"
) ;path-write-text

(define st-aio (pi-config-state AIO-DIR :env '()))

(define (plain s)
  (strip-ansi s)
) ;define

(define (p-index id)
  (list-index (lambda (p) (string=? (pi-config-provider-id p) id))
    (pi-config-state-providers st)
  ) ;list-index
) ;define

(define (line-width s)
  (display-width (plain s))
) ;define

;; 1. 列宽：宽屏三等分（第一列 32，第二列 48，其余给预览）
(check (pi-config-column-widths 120) => '(32 48 40))
;; 2. 中等宽度：第三列变窄但保留（width - 80 >= 12 时为三列）
(check (pi-config-column-widths 92) => '(32 48 12))
;; 3. 窄屏：第三列宽度为 0（隐藏）
;;    80 列进入双列模式：providers 取 32，models 取剩余 48
(check (pi-config-column-widths 80) => '(32 48 0))
(check (pi-config-column-widths 56) => '(28 28 0))
(check (pi-config-column-widths 40) => '(20 20 0))

;; 4. 行数与宽度约束
(let ((lines (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 120 20)
      ) ;lines
     ) ;
  (check (length lines) => 20)
  (check
    (every (lambda (l) (<= (line-width l) 120)) lines)
    =>
    #t
  ) ;check
) ;let

;; 4.1 极端高度行数守恒：在任何高度下生成的行数恰好等于 height，绝不越界触发终端滚屏
(let ((lines-3 (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 80 3)
      ) ;lines-3
      (lines-1 (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 80 1)
      ) ;lines-1
      (lines-0 (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 80 0)
      ) ;lines-0
     ) ;
  (check (length lines-3) => 3)
  (check (length lines-1) => 1)
  (check (length lines-0) => 0)
) ;let

;; 5. 三列内容：providers 标题 + 选中 provider 的模型 + 详情
(let ((text
        (plain
          (string-join (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 120 20)
            "\n"
          ) ;string-join
        ) ;plain
      ) ;text
     ) ;
  (check (string-contains text "providers 3/12 on") => #t)
  (check (string-contains text "kimi-coding") => #t)
  (check (string-contains text "k3.1-pro") => #t)
  (check (string-contains text "baseUrl") => #t)
  (check (string-contains text "auth.json") => #t)
  ;; 可用 ● / 不可用 × 标记：kimi-coding 可用，deepseek 不在白名单
  (check (string-contains text "● kimi-coding") => #t)
  (check (string-contains text "× deepseek") => #t)
  ;; 状态栏显示可用/总数
  (check (string-contains text "3/12 providers") => #t)
) ;let

;; 6. 光标移动改变预览内容：provider 索引 0（google）时不显示 k3.1-pro
(let ((text
        (plain
          (string-join (pi-config-render st (pi-config-cursor (p-index "google") 0) 0 120 20)
            "\n"
          ) ;string-join
        ) ;plain
      ) ;text
     ) ;
  (check (string-contains text "custom-kimi") => #t)
  ;; 中列切到 google，右列标题不应再是 k3.1-pro（状态栏仍会显示默认模型）
  (check (string-contains text "models · google") => #t)
  (check (string-contains text "preview · k3.1-pro") => #f)
) ;let

;; 7. 窄屏隐藏第三列：不出现 baseUrl 详情，焦点仍以品牌蓝呈现
(let* ((raw
         (string-join (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 56 20)
           "\n"
         ) ;string-join
       ) ;raw
       (text (plain raw))
      ) ;
  (check (string-contains text "k3.1-pro") => #t)
  (check (string-contains text "baseUrl") => #f)
  ;; 隐藏预览列后焦点列仍以品牌蓝高亮选中行
  (check (string-contains raw "48;2;54;180;229") => #t)
  ;; 窄屏不出现颜色泄漏：每行可见宽度不超过 56
  (check
    (every (lambda (l) (<= (line-width l) 56))
      (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 56 20)
    ) ;every
    =>
    #t
  ) ;check
) ;let*

;; 8. 激活列不同 → 渲染结果不同（高亮差异）
(let ((a (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 120 20))
      (b (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 1 120 20))
     ) ;
  (check (equal? a b) => #f)
) ;let

;; 9a. 选中行用品牌蓝整行高亮（ranger 风格），底色覆盖整列宽度
(let ((raw
        (string-join (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 120 20)
          "\n"
        ) ;string-join
      ) ;raw
     ) ;
  ;; 焦点列选中行使用 Logo 蓝（#36B4E5）背景
  (check (string-contains raw "48;2;54;180;229") => #t)
  ;; 非焦点列保留项使用中性灰底（#2D3034）
  (check (string-contains raw "48;2;45;48;52") => #t)
  ;; 焦点列边框使用 Logo 蓝，非焦点列边框弱化为深灰（#4E555C）
  (check (string-contains raw "38;2;54;180;229") => #t)
  (check (string-contains raw "38;2;78;85;92") => #t)
  ;; 旧紫色配色不再出现
  (check (string-contains raw "48;2;33;59;73") => #f)
  (check (string-contains raw "48;2;56;46;78") => #f)
  (check (string-contains raw "38;2;167;152;215") => #f)
  ;; 启用标记 ● 使用 Logo 绿，停用标记 × 使用 Logo 红
  (check (string-contains raw "38;2;147;213;11") => #t)
  (check (string-contains raw "38;2;250;66;56") => #t)
) ;let

;; 9b. 焦点切换：旧焦点行降级为灰底，新焦点行使用蓝底
(let* ((focus-0
         (string-join (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 120 20)
           "\n"
         ) ;string-join
       ) ;focus-0
       (focus-1
         (string-join (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 1 120 20)
           "\n"
         ) ;string-join
       ) ;focus-1
      ) ;
  ;; providers 列被聚焦时，选中行出现在蓝色背景中
  (check (string-contains focus-0 "48;2;54;180;229") => #t)
  ;; 切到 models 列后，providers 选中行降级为中性灰底
  (check (string-contains focus-1 "48;2;45;48;52") => #t)
  ;; 两帧渲染结果不同（高亮差异）
  (check (equal? focus-0 focus-1) => #f)
) ;let*

;; 9c. 选中标签页使用蓝底深色字，未选中标签页使用灰色文字
(let ((raw (string-join (pi-config-render st (pi-config-cursor 0 0) 0 120 20) "\n")))
  ;; 选中标签页包含品牌蓝背景与深色前景
  (check (string-contains raw "48;2;54;180;229") => #t)
  (check (string-contains raw "38;2;16;24;32") => #t)
) ;let

;; 9. 状态栏显示配置目录与计数
(let ((text
        (plain
          (string-join (pi-config-render st (pi-config-cursor (p-index "kimi-coding") 0) 0 120 20)
            "\n"
          ) ;string-join
        ) ;plain
      ) ;text
     ) ;
  ;; 目录分隔符随平台变化，与 state 里的目录字符串对齐比较
  (check (string-contains text (pi-config-state-dir st)) => #t)
) ;let

;; 10. 光标夹紧：越界索引被夹到有效范围，不抛错
(check (pair? (pi-config-cursor 99 99)) => #t)
(let ((lines (pi-config-render st (pi-config-cursor 99 99) 0 120 20)))
  (check (length lines) => 20)
) ;let

;; 11. 顶部子标签页栏与 all-in-one 子标签页渲染
(let ((text-p
        (plain (string-join (pi-config-render st (pi-config-cursor 0 0) 0 120 20) "\n"))
      ) ;text-p
      (text-a
        (plain (string-join (pi-config-render st-aio (pi-config-cursor 0 0 1 0 0) 0 120 20)
                 "\n"
               ) ;string-join
        ) ;plain
      ) ;text-a
     ) ;
  (check (string-contains text-p "[providers]") => #t)
  (check (string-contains text-p "all-in-one") => #t)
  (check (string-contains text-a "[all-in-one]") => #t)
  (check (string-contains text-a "chains · 2") => #t)
  (check (string-contains text-a "nodes · fast") => #t)
  (check (string-contains text-a "node #1") => #t)
) ;let

;; 12. 长供应商名与长模型 id 完整渲染（/config providers/models 列拉宽后不再被截断）
;;     使用 qwen-token-plan-cn 供应商与 deepseek-v4.1-flash-1017 模型验证。
(let* ((wide-dir (string-append FIXTURE "/config-tui-wide"))
       (wide-st (pi-config-state wide-dir :env '()))
       (wide-p-index
         (list-index (lambda (p) (string=? (pi-config-provider-id p) "qwen-token-plan-cn"))
           (pi-config-state-providers wide-st)
         ) ;list-index
       ) ;wide-p-index
       (text-120
         (plain (string-join (pi-config-render wide-st (pi-config-cursor wide-p-index 0) 0 120 20)
                  "\n"
                ) ;string-join
         ) ;plain
       ) ;text-120
      ) ;
  ;; 宽屏（120 列）三列模式下，长供应商名与长模型 id 都完整可见
  (check (string-contains text-120 "qwen-token-plan-cn") => #t)
  (check (string-contains text-120 "deepseek-v4.1-flash-1017") => #t)
  ;; 被选中的 qwen-token-plan-cn 带默认标记 *；其下 deepseek-v4.1-flash-1017 也是默认
  (check (string-contains text-120 "● qwen-token-plan-cn *") => #t)
  (check (string-contains text-120 "● deepseek-v4.1-flash-1017 *") => #t)
  ;; preview 列标题也完整展示长模型 id
  (check (string-contains text-120 "preview · deepseek-v4.1-flash-1017") => #t)
  ;; 每行可见宽度不超过 120，三列边框不错位、不重叠
  (check
    (every (lambda (l) (<= (line-width l) 120))
      (pi-config-render wide-st (pi-config-cursor wide-p-index 0) 0 120 20)
    ) ;every
    =>
    #t
  ) ;check
) ;let*

;; 13. 两个标签页的快捷键提示都含 Tab 切页说明（置首，窄屏也能看到）
(let* ((text-p
         (plain (string-join (pi-config-render st (pi-config-cursor 0 0) 0 120 20) "\n"))
       ) ;text-p
       (text-a
         (plain (string-join (pi-config-render st-aio (pi-config-cursor 0 0 1 0 0) 0 120 20)
                  "\n"
                ) ;string-join
         ) ;plain
       ) ;text-a
      ) ;
  (check (string-contains text-p "Tab/1/2 switch") => #t)
  (check (string-contains text-a "Tab/1/2 switch") => #t)
  ;; 提示以 Tab 开头（窄屏首屏可见）
  (check (string-contains text-p "Tab/1/2 switch · ↑↓/jk move") => #t)
  (check (string-contains text-a "Tab/1/2 switch · ↑↓/jk move") => #t)
  ;; all-in-one 页 Space 提示为置顶语义（move to top），不再出现旧文案 space first
  (check (string-contains text-a "space move to top") => #t)
  (check (string-contains text-a "space first") => #f)
  ;; providers 页仍为 space toggle
  (check (string-contains text-p "space toggle") => #t)
) ;let*

(when (file-exists? AIO-DIR)
  (rmtree AIO-DIR #t)
) ;when

(check-report)
