(use-modules (guix build-system cmake)
             (guix packages)
             (roquix packages strata)
             (srfi srfi-64))

(test-begin "strata-package")

(test-equal "Strata packages the checked upstream release"
  "0.2.47" (package-version strata-hip))

(test-equal "ROCKTAKEY's fork is based on the checked release"
  "0.2.47-2.466d384" (package-version strata-hip-rocktakey))

(test-equal "The fork uses the same HIP and server patches"
  (origin-patches (package-source strata-hip))
  (origin-patches (package-source strata-hip-rocktakey)))

(test-eq "Strata uses the CMake build system"
  cmake-build-system (package-build-system strata-hip))

(test-assert "HIP runtime and BLAS are Guix-managed inputs"
  (let ((inputs (map car (package-inputs strata-hip))))
    (and (member "rocm-hip-runtime" inputs)
         (member "hipblas" inputs))))

;; During a fresh Qwen4 setup, the GGUF converter reads the zstd-compressed
;; manifest from the downloaded .strata file.  Guix disables setup's pip fallback.
(test-assert "Qwen4 conversion has python-zstandard to decompress the .strata manifest"
  (assoc "python-zstandard" (package-inputs strata-hip)))

(test-equal "Strata supports the Linux HIP platform"
  '("x86_64-linux") (package-supported-systems strata-hip))

(let ((runner (test-runner-current)))
  (test-end "strata-package")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
