;;; build.el -*- lexical-binding: t; -*-
(add-to-list 'load-path (file-name-directory load-file-name))
(require 'org-static-blog)
(require 'htmlize)
(require 'hacks)

;;; Settings

(defun coba-file-string (filename)
  "Return the contents of FILENAME as a string."
  (with-temp-buffer
    (insert-file-contents filename)
    (buffer-string)))

(setq make-backup-files nil
      org-confirm-babel-evaluate nil
      org-export-with-toc nil
      org-export-with-section-numbers nil
      org-html-htmlize-output-type 'css
      org-html-htmlize-font-prefix "htmlize-"
      org-html-head-include-default-style nil
      org-html-footnotes-section "<div id=\"footnotes\">
  <!-- I <3 %s -->
<div id=\"text-footnotes\">
%s
</div>
</div>")

(org-babel-do-load-languages 'org-babel-load-languages '((dot . t)))

(setq org-static-blog-publish-title "Coba"
      org-static-blog-publish-url "."
      org-static-blog-publish-directory "public/"
      org-static-blog-posts-directory "posts/"
      org-static-blog-drafts-directory "drafts/"
      org-static-blog-archive-file "posts.html"
      org-static-blog-enable-tags t
      org-static-blog-enable-og-tags t
      org-static-blog-langcode "en"
      org-static-blog-texts '((date-format ("en" . "%Y-%m-%d")))
      org-static-blog-page-header (coba-file-string "morsels/header.html")
      org-static-blog-page-preamble (coba-file-string "morsels/preamble.html")
      org-static-blog-page-postamble (coba-file-string "morsels/postamble.html"))

;;; Tweaks that wrap org-static-blog

;; The site uses relative urls, but the feed needs absolute ones.
(define-advice org-static-blog-assemble-rss (:around (fn) coba-absolute-urls)
  (let ((org-static-blog-publish-url "https://cobac.eu/"))
    (funcall fn)))

;; Resolve relative paths (e.g. babel outputs) from the post's directory.
(define-advice org-static-blog-render-post-content (:around (fn post) coba-post-directory)
  (let* ((post (expand-file-name post))
         (default-directory (file-name-directory post)))
    (funcall fn post)))

;; Emacs lock files (.#foo.org) are dangling symlinks: skip them.
(dolist (fn '(org-static-blog-get-post-filenames org-static-blog-get-draft-filenames))
  (advice-add fn :filter-return (lambda (files) (seq-filter #'file-exists-p files))))

;;; Helpers

(defun coba-date (post)
  (format-time-string (org-static-blog-gettext 'date-format)
                      (org-static-blog-get-date post)))

(defun coba-newest-first (posts)
  (sort posts (lambda (x y) (time-less-p (org-static-blog-get-date y)
                                         (org-static-blog-get-date x)))))

(defun coba-write-page (filename content)
  "Write CONTENT, wrapped in the site template, to FILENAME in the public dir."
  (org-static-blog-with-find-file
   (concat-to-dir org-static-blog-publish-directory filename)
   (org-static-blog-template org-static-blog-publish-title content)))

;;; Overrides of org-static-blog's markup

(defun org-static-blog-get-date (post)
  "Return the `#+date:' of POST, or nil if it has none."
  (with-temp-buffer
    (insert-file-contents post)
    (let ((case-fold-search t))
      (when (re-search-forward "^#\\+date:[ ]*[[<]?\\([^]>]+\\)[]>]?$" nil t)
        (date-to-time (match-string 1))))))

(defun org-static-blog-post-taglist (post)
  (mapconcat (lambda (tag)
               (format "\n<a href=\"%s\">%s</a>"
                       (org-static-blog-get-absolute-url (concat "tags.html#" (downcase tag)))
                       tag))
             (org-static-blog-get-tags post) ""))

(defun org-static-blog-post-preamble (post)
  (concat
   "<div class=\"title-with-tags\">\n"
   (format "<h1 class=\"post-title\"><a href=\"%s\">%s</a></h1>\n"
           (org-static-blog-get-post-url post)
           (org-static-blog-get-title post))
   "<div class=\"taglist\">\n" (org-static-blog-post-taglist post) "</div>\n"
   "</div>\n"
   (when (org-static-blog-get-date post)
     (format "<div class=\"post-date\">\n~ %s</div>" (coba-date post)))))

(defun org-static-blog-post-postamble (_post) "")

(defun org-static-blog-get-post-summary (post &optional no-tags)
  (let ((tags (if no-tags "" (org-static-blog-post-taglist post))))
    (concat
     "<li>\n"
     (format "<span class=\"post-date\">\n%s</span>" (coba-date post))
     (format " ~ <a class=\"post-title-inline\" href=\"%s\">%s</a>\n"
             (org-static-blog-get-post-url post)
             (org-static-blog-get-title post))
     (unless (string-empty-p tags)
       (format "~<span class=\"taglist\">%s</span>" tags))
     "</li>\n")))

(defun org-static-blog-assemble-archive ()
  (coba-write-page
   org-static-blog-archive-file
   (concat "<ul>\n"
           (mapconcat #'org-static-blog-get-post-summary
                      (coba-newest-first (org-static-blog-get-post-filenames)) "")
           "</ul>\n")))

(defun org-static-blog-assemble-tags ()
  "Write a single page listing every tag, without per-tag pages."
  (coba-write-page
   org-static-blog-tags-file
   (mapconcat (lambda (entry)
                (let ((tag (downcase (car entry))))
                  (concat
                   (format "<li><span class=\"tag-title\" id=\"%s\">%s</span>\n<ul>\n" tag tag)
                   (mapconcat (lambda (post) (org-static-blog-get-post-summary post t))
                              (coba-newest-first (cdr entry)) "")
                   "</ul>\n</li>")))
              (sort (org-static-blog-get-tag-tree)
                    (lambda (x y) (string< (car x) (car y))))
              "")))

(defun org-static-blog-assemble-index ()
  "Write index-00.html to index-59.html, cycling through `morsels/root-variants'.
The webserver picks one based on the current second."
  (let ((variants (mapcar #'coba-file-string
                          (directory-files "morsels/root-variants" t "\\.html\\'"))))
    (dotimes (i 60)
      (coba-write-page (format "index-%02d.html" i)
                       (nth (mod i (length variants)) variants)))))

(org-static-blog-publish t)
