(import (scheme base) (scheme process-context) (liii gfsh builtin rm))
(exit (eval-builtin-rm (list-tail (command-line) 4)))
