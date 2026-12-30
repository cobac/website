;;; hacks.el -*- lexical-binding: t; -*-
;; Stable, readable ids for headings and figures instead of "#orga1b2c3".
;; Trimmed from https://github.com/alphapapa/unpackaged.el#export-to-html-with-useful-anchors
(require 'cl-lib)
(require 'ox)

(defun coba-unique-ref (ref cache)
  "Return REF, suffixed with --1, --2... if already present in CACHE."
  (let ((candidate ref) (n 0))
    (while (assoc candidate cache)
      (setq candidate (format "%s--%d" ref (cl-incf n))))
    candidate))

(defun coba-readable-ref (datum cache)
  "Return a unique id for DATUM if it is a heading or a figure, else nil."
  (let* ((title (org-element-property :raw-value datum))
         (link (and (eq (org-element-type datum) 'paragraph)
                    (org-element-map datum 'link #'identity nil t)))
         (name (cond (title title)
                     (link (concat "fig-" (file-name-base (org-element-property :path link)))))))
    (when name
      (coba-unique-ref (url-hexify-string (substring-no-properties name)) cache))))

(defun coba-org-export-get-reference (datum info)
  "Like `org-export-get-reference', but prefer `coba-readable-ref'."
  (let ((cache (plist-get info :internal-references)))
    (or (car (rassq datum cache))
        (let ((ref (or (coba-readable-ref datum cache)
                       (org-export-format-reference (org-export-new-reference cache)))))
          (push (cons ref datum) cache)
          (plist-put info :internal-references cache)
          ref))))

(advice-add 'org-export-get-reference :override #'coba-org-export-get-reference)

(provide 'hacks)
