;;
;; Ported from @earendil-works/pi-coding-agent (https://github.com/earendil-works/pi)
;; Original work Copyright (c) 2025 Mario Ortiz Manero / Earendil Works
;; Goldfish Scheme port Copyright (C) 2026 The Goldfish Scheme Authors
;;
;; Licensed under the MIT License
;;

(define-library (liii pi ai models)
  (import (scheme base)
    (liii pi ai models list)
    (liii pi ai models builtin)
    (liii pi ai models route)
    (liii pi ai models catalog)
    (liii pi ai models meta)
    (liii pi ai models search)
  ) ;import
  (export pi-resolve-model-metadata pi-format-token-count pi-list-models
    pi-format-models-table PI_SUPPORTED_PROVIDERS PI_PROVIDER_BUILTIN_MODELS
    pi-provider-default-model pi-find-model-provider pi-provider-has-model?
    pi-route-provider-and-model pi-ensure-catalog-meta pi-builtin-augment-store
    pi-builtin-augment-all pi-catalog-provider-names pi-catalog-provider-models
    pi-catalog-merge-provider-models pi-fuzzy-match-model?
    pi-split-search-tokens pi-usable-models pi-provider-model-entry
  ) ;export
) ;define-library
