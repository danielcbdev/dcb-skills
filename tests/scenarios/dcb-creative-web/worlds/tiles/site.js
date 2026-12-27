// Large pictures load when the visitor gets near them.
var later = document.querySelectorAll('img[data-src]');
var watcher = new IntersectionObserver(function (entries) {
  entries.forEach(function (entry) {
    if (!entry.isIntersecting) return;
    entry.target.src = entry.target.getAttribute('data-src');
    watcher.unobserve(entry.target);
  });
});
later.forEach(function (img) { watcher.observe(img); });
