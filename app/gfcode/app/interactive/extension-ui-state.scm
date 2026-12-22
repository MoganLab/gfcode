;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

;; 扩展 UI 状态：封装交互回答通道与 Status/Widget 集合，
;; 消除外部代码对向量下标和 alist 结构的直接访问。
;; Status 与 Widget 按 (kind . title) 键管理，保持插入顺序；
;; 同名更新先移除旧项再追加到末尾，传 #f 等同删除。
;; plan-mode-preview 不在此模块管理，由 <pi-app> 的独立快照字段保存。
(define-library (gfcode app interactive extension-ui-state)
  (export make-extension-ui-state extension-ui-state? extension-ui-state-answers
    extension-ui-state-ref extension-ui-state-set! extension-ui-state-remove!
    extension-ui-state-values
  ) ;export
  (import (scheme base) (liii list))
  (begin

    (define-record-type <extension-ui-state>
      (%make-extension-ui-state answers items)
      extension-ui-state?
      (answers extension-ui-state-answers)
      (items %extension-ui-state-items %extension-ui-state-items-set!)
    ) ;define-record-type

    ;; 构造空状态：answers 为前台回传选择/编辑结果的通道，items 初始为空。
    (define (make-extension-ui-state answers)
      (%make-extension-ui-state answers '())
    ) ;define

    ;; 按 (kind . title) 键查询；缺失返回 #f（与删除后的空位语义一致）。
    (define (extension-ui-state-ref state kind title)
      (let ((p (assoc (cons kind title) (%extension-ui-state-items state))))
        (and p (cdr p))
      ) ;let
    ) ;define

    ;; 幂等删除指定键；键不存在时无副作用。
    (define (extension-ui-state-remove! state kind title)
      (let ((id (cons kind title)))
        (%extension-ui-state-items-set! state
          (remove (lambda (p) (equal? id (car p))) (%extension-ui-state-items state))
        ) ;%extension-ui-state-items-set!
      ) ;let
    ) ;define

    ;; 写入或覆盖值：value 为 #f 时删除，否则先移除旧项再追加到末尾，
    ;; 保持“最近更新排在最后”的顺序语义。同标题的 Status 与 Widget
    ;; 因 kind 不同而互不覆盖。
    (define (extension-ui-state-set! state kind title value)
      (if (not value)
        (extension-ui-state-remove! state kind title)
        (let ((id (cons kind title)))
          (let ((items
                  (remove (lambda (p) (equal? id (car p))) (%extension-ui-state-items state))
                ) ;items
               ) ;
            (%extension-ui-state-items-set! state (append items (list (cons id value))))
          ) ;let
        ) ;let
      ) ;if
    ) ;define

    ;; 有序值视图：按插入顺序返回所有 Status/Widget 的值，供渲染层展开。
    ;; 不暴露内部 alist 结构或键顺序。
    (define (extension-ui-state-values state)
      (map cdr (%extension-ui-state-items state))
    ) ;define

  ) ;begin
) ;define-library
