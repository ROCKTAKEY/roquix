;; Use the checkout's CLI even when the installed channel predates it.
(use-modules (roquix extensions prune-registry-inputs))
(chdir (dirname (dirname (canonicalize-path (current-filename)))))
(guix-prune-registry-inputs "--ecosystem=crates.io")
