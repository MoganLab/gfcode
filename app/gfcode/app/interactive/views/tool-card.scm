;;
;; Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (gfcode app interactive views tool-card)
  (export make-tool-card tool-card? tool-card-component? tool-card-expanded?
    tool-card-set-expanded! tool-card-set-output! tool-card-set-complete!
    tool-card-set-started-at! tool-card-started-at tool-card-pending-bash?
    %tool-card-abort! %tool-card-set-on-complete! %tool-card-live-view
    %tool-card-raw-diff %tool-now-ms %tool-card-apply-diff! %tool-diff-counts
  ) ;export
  (import (scheme base)
    (scheme time)
    (liii string)
    (liii tui component)
    (liii tui mouse)
    (liii tui text-width)
    (gfcode app interactive renderers)
    (gfcode app interactive views cache)
    (gfcode app interactive views highlight-view)
    (gfcode app interactive views ansi-lines)
    (gfcode app interactive views theme)
    (gfcode app interactive views wrap)
  ) ;import
  (begin

    (define-record-type <tool-card>
      (%make-tool-card tool-name args status result expanded? started-at
        ended-at duration-ms on-complete render-cache card-render-cache
        diff-status diff-text added-lines removed-lines highlight-view
      ) ;%make-tool-card
      tool-card?
      (tool-name %tool-card-name)
      (args %tool-card-args)
      (status %tool-card-status %tool-card-status-set!)
      (result %tool-card-result %tool-card-result-set!)
      (expanded? %tool-card-expanded? %tool-card-expanded?-set!)
      (started-at %tool-card-started-at %tool-card-started-at-set!)
      (ended-at %tool-card-ended-at %tool-card-ended-at-set!)
      (duration-ms %tool-card-duration-ms %tool-card-duration-ms-set!)
      (on-complete %tool-card-on-complete %tool-card-on-complete-set!)
      (render-cache %tool-card-render-cache %tool-card-render-cache-set!)
      (card-render-cache %tool-card-card-render-cache)
      (diff-status %tool-card-diff-status %tool-card-diff-status-set!)
      (diff-text %tool-card-diff-text %tool-card-diff-text-set!)
      (highlight-view %tool-card-view)
      (added-lines %tool-card-added-lines %tool-card-added-lines-set!)
      (removed-lines %tool-card-removed-lines %tool-card-removed-lines-set!)
    ) ;define-record-type

    (define (%tool-card-live-view card)
      (let ((st (component-data card)))
        (and (eq? (%tool-card-status st) 'success)
          (eq? (%tool-card-diff-status st) 'ready)
          (string? (%tool-card-diff-text st))
          (%tool-card-view st)
        ) ;and
      ) ;let
    ) ;define
    (define (%tool-card-raw-diff card)
      (%tool-card-diff-text (component-data card))
    ) ;define

    (define (%tool-now-ms)
      (* 1000.0 (/ (current-jiffy) (jiffies-per-second)))
    ) ;define

    (define (tool-card-set-expanded! card flag)
      (%tool-card-expanded?-set! (component-data card) flag)
    ) ;define

    (define (tool-card-started-at card)
      (%tool-card-started-at (component-data card))
    ) ;define

    (define (tool-card-set-started-at! card t)
      (%tool-card-started-at-set! (component-data card) t)
    ) ;define

    (define (tool-card-pending-bash? card)
      (and (tool-card-component? card)
        (let ((st (component-data card)))
          (and (eq? (%tool-card-status st) 'pending)
            (string=? (%tool-card-name st) "bash")
          ) ;and
        ) ;let
      ) ;and
    ) ;define

    (define (tool-card-expanded? card)
      (%tool-card-expanded? (component-data card))
    ) ;define

    (define (tool-card-component? obj)
      (and (component? obj) (tool-card? (component-data obj)))
    ) ;define

    (define (tool-card-set-output! card result)
      (%tool-card-result-set! (component-data card) result)
    ) ;define
    (define (%tool-card-set-on-complete! card proc)
      (%tool-card-on-complete-set! (component-data card) proc)
    ) ;define
    (define (tool-card-set-complete! card result is-error? duration-ms)
      (let ((st (component-data card)))
        (let ((on-complete (%tool-card-on-complete st)))
          (%tool-card-result-set! st result)
          (%tool-card-status-set! st (if is-error? 'error 'success))
          (%tool-card-ended-at-set! st (%tool-now-ms))
          (%tool-card-duration-ms-set! st duration-ms)
          (%tool-card-on-complete-set! st #f)
          (when on-complete
            (on-complete card)
          ) ;when
        ) ;let
      ) ;let
    ) ;define
    (define (%tool-card-abort! card)
      (tool-card-set-complete! card (%tool-card-result (component-data card)) #t #f)
    ) ;define

    (define (%tool-card-apply-diff! card text added removed)
      (let ((st (component-data card)))
        (cond
         ((or (not (member (%tool-card-name st) '("write" "edit")))
            (%tool-card-diff-status st)
          ) ;or
          'ignored
         ) ;
         ((eq? (%tool-card-status st) 'pending) #f)
         ((not (eq? (%tool-card-status st) 'success)) 'ignored)
         (added (%tool-card-diff-status-set! st 'ready)
           (%tool-card-diff-text-set! st text)
           (when (string? text)
             (%highlight-reset! (%tool-card-view st))
           ) ;when
           (%tool-card-added-lines-set! st added)
           (%tool-card-removed-lines-set! st removed)
           'changed
         ) ;added
         (else (%tool-card-diff-status-set! st 'skipped) 'ignored)
        ) ;cond
      ) ;let
    ) ;define

    (define (%tool-elapsed-text started)
      (let ((elapsed
              (* 1000 (quotient (inexact->exact (floor (- (%tool-now-ms) started))) 1000))
            ) ;elapsed
           ) ;
        (string-append "Elapsed " (format-tool-duration elapsed))
      ) ;let
    ) ;define
    (define (%tool-timer-text st)
      (if (not (string=? (%tool-card-name st) "bash"))
        #f
        (let ((started (%tool-card-started-at st))
              (status (%tool-card-status st))
              (duration (%tool-card-duration-ms st))
             ) ;
          (cond
           ((and (not (eq? status 'pending)) (number? duration))
            (string-append "Took " (format-tool-duration duration))
           ) ;
           ((not started) #f)
           ((eq? status 'pending) (%tool-elapsed-text started))
           (else
             (string-append "Took "
               (format-tool-duration (- (or (%tool-card-ended-at st) (%tool-now-ms)) started))
             ) ;string-append
           ) ;else
          ) ;cond
        ) ;let
      ) ;if
    ) ;define
    (define (%tool-bg status)
      (case status
       ((success) %bg-success)
       ((error) %bg-error)
       (else %bg-pending)
      ) ;case
    ) ;define
    (define (%cached-bash-result-lines st result width)
      (let ((key (list result width (%tool-card-expanded? st))))
        (let ((cache (%tool-card-render-cache st)))
          (if (and (pair? cache) (equal? (car cache) key))
            (cdr cache)
            (let ((lines (format-bash-tool-result-lines result width (%tool-card-expanded? st))))
              (%tool-card-render-cache-set! st (cons key lines))
              lines
            ) ;let
          ) ;if
        ) ;let
      ) ;let
    ) ;define

    (define (%style-segments segs)
      (apply string-append
        (map
          (lambda (seg)
            (let ((role (car seg)) (text (cdr seg)))
              (string-append (case role
                              ((bold) %fg-title)
                              ((accent) %fg-accent)
                              ((warning) %fg-warning)
                              (else %fg-output)
                             ) ;case
                text
                (if (eq? role 'bold) %bold-reset %fg-reset)
              ) ;string-append
            ) ;let
          ) ;lambda
          segs
        ) ;map
      ) ;apply
    ) ;define

    (define (%render-bash-tool-card st width)
      (let* ((bg (%tool-bg (%tool-card-status st)))
             (content-width (max 1 (- width 2)))
             (title-segs (format-tool-call-segments (%tool-card-name st) (%tool-card-args st))
             ) ;title-segs
             (title-lines (wrap-text (%style-segments title-segs) content-width))
             (result (%tool-card-result st))
             (result-lines (%cached-bash-result-lines st result content-width))
             (timer (%tool-timer-text st))
             (title-rows
               (map (lambda (line) (apply-card-bg (string-append " " line) width bg ""))
                 title-lines
               ) ;map
             ) ;title-rows
             (rest-body (append (if (null? result-lines) '() (cons "" result-lines))
                          (if timer (list "" timer) '())
                        ) ;append
             ) ;rest-body
             (rest-rows
               (map (lambda (line) (apply-card-bg (string-append " " line) width bg %fg-output))
                 rest-body
               ) ;map
             ) ;rest-rows
             (pad-rows (list (apply-card-bg "" width bg %fg-output)))
            ) ;
        (append pad-rows title-rows rest-rows pad-rows (list ""))
      ) ;let*
    ) ;define

    (define (%tool-preview-lines tool-name status)
      (cond
       ((and (string=? tool-name "read") (not (eq? status 'error))) 0)
       ((or (string=? tool-name "write") (string=? tool-name "edit")) 10)
       ((string=? tool-name "grep") 15)
       ((or (string=? tool-name "find") (string=? tool-name "ls")) 20)
       (else 10)
      ) ;cond
    ) ;define

    (define (render-tool-card-lines tool-name args status result width expanded?
              counts view
            ) ;render-tool-card-lines
      (let* ((bg (%tool-bg status))
             (content-width (max 1 (- width 2)))
             (base-segs (format-tool-call-segments tool-name args))
             (title (string-append (%style-segments base-segs)
                      (if counts (string-append " " counts) "")
                    ) ;string-append
             ) ;title
             (title-rows
               (map (lambda (line) (apply-card-bg (string-append " " line) width bg ""))
                 (wrap-text title content-width)
               ) ;map
             ) ;title-rows
             (visual (%diff-card-rows view expanded? width bg))
             (res-lines (if (and (not visual) result)
                          (format-tool-result-lines tool-name
                            result
                            :max-lines (%tool-preview-lines tool-name status)
                            :expanded? expanded?
                          ) ;format-tool-result-lines
                          '()
                        ) ;if
             ) ;res-lines
             (out-rows
               (if visual
                 visual
                 (if (null? res-lines)
                   '()
                   (cons (apply-card-bg "" width bg %fg-output)
                     (%card-body-lines (string-join res-lines "\n")
                       width
                       1
                       1
                       (lambda (line)
                         (list (apply-card-bg (string-append " " %fg-output line) width bg ""))
                       ) ;lambda
                     ) ;%card-body-lines
                   ) ;cons
                 ) ;if
               ) ;if
             ) ;out-rows
             (pad-rows (list (apply-card-bg "" width bg %fg-output)))
            ) ;
        (append pad-rows title-rows out-rows pad-rows (list ""))
      ) ;let*
    ) ;define

    (define (%tool-card-cache-key st width timer)
      (list (%tool-card-name st)
        (%tool-card-args st)
        (%tool-card-status st)
        (%tool-card-result st)
        width
        (%tool-card-expanded? st)
        timer
        %diff-theme-revision
        (%highlight-revision (%tool-card-view st))
        (%highlight-status (%tool-card-view st))
        (%tool-card-diff-status st)
        (%tool-card-diff-text st)
        (%tool-card-added-lines st)
        (%tool-card-removed-lines st)
      ) ;list
    ) ;define

    (define (%render-tool-card st width timer)
      (let ((cache (%tool-card-card-render-cache st))
            (key (%tool-card-cache-key st width timer))
           ) ;
        (if (and (render-cache? cache) (equal? (%render-cache-key cache) key))
          (%render-cache-lines cache)
          (%cache-set-lines! cache
            key
            (let ((tool-name (%tool-card-name st)))
              (cond ((<= width 0) '())
                    ((string=? tool-name "bash") (%render-bash-tool-card st width))
                    (else
                      (render-tool-card-lines tool-name
                        (%tool-card-args st)
                        (%tool-card-status st)
                        (or (%tool-card-diff-text st) (%tool-card-result st))
                        width
                        (%tool-card-expanded? st)
                        (and (eq? (%tool-card-diff-status st) 'ready)
                          (%tool-diff-counts (%tool-card-added-lines st) (%tool-card-removed-lines st))
                        ) ;and
                        (%tool-card-view st)
                      ) ;render-tool-card-lines
                    ) ;else
              ) ;cond
            ) ;let
          ) ;%cache-set-lines!
        ) ;if
      ) ;let
    ) ;define

    (define (%tool-card-expandable? st)
      (or (not (eq? (%tool-card-status st) 'pending))
        (and (string=? (%tool-card-name st) "bash")
          (number? (%tool-card-started-at st))
        ) ;and
      ) ;or
    ) ;define

    (define (make-tool-card tool-name args status . maybe-result)
      (let* ((result (if (pair? maybe-result) (car maybe-result) #f))
             (duration (if (> (length maybe-result) 1) (cadr maybe-result) #f))
             (st (%make-tool-card tool-name
                   args
                   status
                   result
                   #f
                   (if (eq? status 'pending) (%tool-now-ms) #f)
                   #f
                   duration
                   #f
                   #f
                   (%make-render-cache #f '())
                   #f
                   #f
                   #f
                   #f
                   (%new-highlight-view)
                 ) ;%make-tool-card
             ) ;st
             (card
               (make-component
                 :render
                 (lambda (self width) (%render-tool-card st width (%tool-timer-text st)))
                 :handle-mouse
                 (lambda (self ev)
                   (if (and (mouse-event-click? ev)
                         (eq? (mouse-event-button ev) 'left)
                         (%tool-card-expandable? st)
                       ) ;and
                     (begin
                       (%tool-card-expanded?-set! st (not (%tool-card-expanded? st)))
                       #t
                     ) ;begin
                     #f
                   ) ;if
                 ) ;lambda
               ) ;make-component
             ) ;card
            ) ;
        (component-data-set! card st)
        card
      ) ;let*
    ) ;define

  ) ;begin
) ;define-library
