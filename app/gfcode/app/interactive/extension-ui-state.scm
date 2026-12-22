;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 扩展 UI 状态：回答通道 + Status 集合 + Widget 集合。
;;
;; Status 与 Widget 共用一张按 (kind . title) 键的有序表，保持插入顺序：
;; 同名更新先移除旧项再追加到末尾，#f 等同删除。
;; Widget 值用 <extension-widget> 记录保存原始行列表与规范化位置
;; （above / below / legacy），位置由可选 options 中的 placement 决定，
;; 缺省为 legacy，渲染时归入底部旧式区域，保持旧调用布局不变。
;;
;; 兼容：extension-ui-state-ref / extension-ui-state-values 仍返回 Widget
;; 的原始行列表（解包记录），因此未迁移的调用方与既有测试不受影响。
;; 渲染层改用分组查询接口按位置取值，不再依赖内部 alist 结构。
(define-library (gfcode app interactive extension-ui-state)
  (export make-extension-ui-state extension-ui-state? extension-ui-state-answers
    extension-ui-state-ref extension-ui-state-set! extension-ui-state-remove!
    extension-ui-state-values extension-widget? extension-widget-lines
    extension-widget-placement extension-ui-state-widget-ref
    extension-ui-state-status-values extension-ui-state-widget-values
  ) ;export
  (import (scheme base) (liii list))
  (begin

    (define-record-type <extension-widget>
      (make-extension-widget lines placement)
      extension-widget?
      (lines extension-widget-lines)
      (placement extension-widget-placement)
    ) ;define-record-type

    (define-record-type <extension-ui-state>
      (%make-extension-ui-state answers items)
      extension-ui-state?
      (answers extension-ui-state-answers)
      (items %extension-ui-state-items %extension-ui-state-items-set!)
    ) ;define-record-type

    (define (make-extension-ui-state answers)
      (%make-extension-ui-state answers '())
    ) ;define

    ;; 规范化 placement：aboveEditor -> above，belowEditor -> below，
    ;; 其余（缺失、未知）-> legacy，保持旧式 Widget 渲染在底部区域。
    (define (normalize-placement options)
      (let ((p (and (pair? options) (assq 'placement options))))
        (cond
         ((and p (eq? (cdr p) 'aboveEditor)) 'above)
         ((and p (eq? (cdr p) 'belowEditor)) 'below)
         (else 'legacy)
        ) ;cond
      ) ;let
    ) ;define

    (define (%entry-value entry)
      (let ((v (cdr entry)))
        (if (extension-widget? v) (extension-widget-lines v) v)
      ) ;let
    ) ;define

    (define (extension-ui-state-ref state kind title)
      (let ((p (assoc (cons kind title) (%extension-ui-state-items state))))
        (and p (%entry-value p))
      ) ;let
    ) ;define

    (define (extension-ui-state-widget-ref state title)
      (let ((p (assoc (cons 'widget title) (%extension-ui-state-items state))))
        (and p (extension-widget? (cdr p)) (cdr p))
      ) ;let
    ) ;define

    (define (extension-ui-state-remove! state kind title)
      (let ((id (cons kind title)))
        (%extension-ui-state-items-set! state
          (remove (lambda (p) (equal? id (car p))) (%extension-ui-state-items state))
        ) ;%extension-ui-state-items-set!
      ) ;let
    ) ;define

    (define* (extension-ui-state-set! state kind title value (options '()))
      (if (not value)
        (extension-ui-state-remove! state kind title)
        (let ((id (cons kind title))
              (stored (if (eq? kind 'widget)
                        (make-extension-widget value (normalize-placement options))
                        value
                      ) ;if
              ) ;stored
             ) ;
          (let ((items
                  (remove (lambda (p) (equal? id (car p))) (%extension-ui-state-items state))
                ) ;items
               ) ;
            (%extension-ui-state-items-set! state (append items (list (cons id stored))))
          ) ;let
        ) ;let
      ) ;if
    ) ;define*

    ;; 兼容视图：按插入顺序返回解包后的值（Status 字符串、Widget 行列表）。
    (define (extension-ui-state-values state)
      (map %entry-value (%extension-ui-state-items state))
    ) ;define

    (define (extension-ui-state-status-values state)
      (map cdr
        (filter
          (lambda (p) (eq? (car (car p)) 'status))
          (%extension-ui-state-items state)
        ) ;filter
      ) ;map
    ) ;define

    (define (extension-ui-state-widget-values state placement)
      (map (lambda (p) (extension-widget-lines (cdr p)))
        (filter
          (lambda (p)
            (and (eq? (car (car p)) 'widget)
              (extension-widget? (cdr p))
              (eq? (extension-widget-placement (cdr p)) placement)
            ) ;and
          ) ;lambda
          (%extension-ui-state-items state)
        ) ;filter
      ) ;map
    ) ;define

  ) ;begin
) ;define-library
