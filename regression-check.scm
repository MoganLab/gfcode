(import (scheme base)
  (liii check)
  (liii os)
  (liii path)
  (liii gfsh state)
  (gfcode guard config)
  (gfcode guard tool-adapter)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define policy (sh-guard-load-policy "."))
(define ws (getcwd))
(define (eff cmd) (sh-guard-decision-effect (sh-guard-check-bash cmd ws policy)))

(check (eff "echo hi > /tmp/x.txt") => 'allow)
(check (eff "echo hi > /c/Windows/x.txt") => 'block)
(check (eff "echo hi > /dev/null") => 'allow)

(check-report)
