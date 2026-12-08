// The light/dark switch in the nav. It ships `hidden`, because without JavaScript it could do nothing; the page
// then follows the system, which is also what it does until somebody picks.
//
// Picking the theme the system already has forgets the choice rather than storing it, so the page goes back to
// following the system. That is the only way back, and it needs no third button.
const root = document.documentElement;
const dark = matchMedia('(prefers-color-scheme: dark)');
const buttons = document.querySelectorAll<HTMLButtonElement>('[data-theme-pick]');
// Their media queries are right until somebody picks; then the browser's own chrome should follow the pick.
const metas = document.querySelectorAll<HTMLMetaElement>('meta[name="theme-color"]');
const system = () => (dark.matches ? 'dark' : 'light');

function show() {
  const now = root.dataset.theme ?? system();
  buttons.forEach((button) => button.setAttribute('aria-pressed', String(button.dataset.themePick === now)));
  // The background as the CSS resolved it, so the colours live in global.css alone.
  const background = getComputedStyle(document.body).backgroundColor;
  metas.forEach((meta) => (meta.content = background));
}

function pick(theme: string) {
  const chosen = theme === system() ? undefined : theme;
  try {
    if (chosen) localStorage.setItem('theme', chosen);
    else localStorage.removeItem('theme');
  } catch {
    /* storage blocked: the choice lasts for this page only */
  }
  if (chosen) root.dataset.theme = chosen;
  else delete root.dataset.theme;
  show();
}

buttons.forEach((button) => button.addEventListener('click', () => pick(button.dataset.themePick!)));
document.querySelector('[data-theme-switch]')?.removeAttribute('hidden');
dark.addEventListener('change', show);
show();
