const page = document.getElementById('page');
const photos = [...document.querySelectorAll('.photos .card')];
const viewer = document.querySelector('.viewer');
const picture = viewer.querySelector('img');
const caption = viewer.querySelector('p');
let current = 0;

function show(index) {
  current = (index + photos.length) % photos.length;
  const source = photos[current].querySelector('img');
  picture.src = source.src;
  picture.alt = source.alt;
  caption.textContent = photos[current].querySelector('span').textContent;
}

function open(index) {
  show(index);
  viewer.hidden = false;
  page.inert = true;
  document.body.style.overflow = 'hidden';
  viewer.querySelector('[data-close]').focus();
}

function close() {
  viewer.hidden = true;
  page.inert = false;
  document.body.style.overflow = '';
}

photos.forEach((photo, index) => photo.addEventListener('click', () => open(index)));
viewer.querySelector('[data-close]').addEventListener('click', close);
viewer.querySelectorAll('[data-go]').forEach((button) => {
  button.addEventListener('click', () => show(current + Number(button.dataset.go)));
});
document.addEventListener('keydown', (event) => {
  if (viewer.hidden) return;
  if (event.key === 'Escape') close();
  if (event.key === 'ArrowLeft') show(current - 1);
  if (event.key === 'ArrowRight') show(current + 1);
});
