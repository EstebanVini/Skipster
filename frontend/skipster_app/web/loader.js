window.addEventListener('flutter-first-frame', function () {
  var l = document.getElementById('skipster-loader');
  if (!l) return;
  l.classList.add('done');
  setTimeout(function () { l.remove(); }, 400);
});
