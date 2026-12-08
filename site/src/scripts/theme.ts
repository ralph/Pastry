// The light/dark switch in the nav. Its buttons ship `hidden`, because without JavaScript they could do nothing;
// the page then follows the system, which is also what it does until somebody picks.
//
// Picking the theme the system already has forgets the choice rather than storing it, so the page goes back to
// following the system. That is the only way back, and it needs no third button.
const root = document.documentElement;
const dark = matchMedia('(prefers-color-scheme: dark)');
const buttons = document.querySelectorAll<HTMLButtonElement>('[data-theme-pick]');

const effective = () => root.dataset.theme ?? (dark.matches ? 'dark' : 'light');

// The browser's own chrome follows the page too: both theme-color metas take the chosen background, or go back
// to the one their media query picks.
const metas = document.querySelectorAll<HTMLMetaElement>('meta[name="theme-color"]');
const background = { light: '#fffaf8', dark: '#171114' } as const;

function show() {
  const now = effective();
  metas.forEach((meta) => {
    const own = meta.media.includes('dark') ? background.dark : background.light;
    meta.content = root.dataset.theme ? background[now as 'light' | 'dark'] : own;
  });
  buttons.forEach((button) => button.setAttribute('aria-pressed', String(button.dataset.themePick === now)));
}

function pick(theme: string) {
  const system = dark.matches ? 'dark' : 'light';
  try {
    if (theme === system) localStorage.removeItem('theme');
    else localStorage.setItem('theme', theme);
  } catch {
    /* storage blocked: the choice lasts for this page only */
  }
  if (theme === system) delete root.dataset.theme;
  else root.dataset.theme = theme;
  show();
}

buttons.forEach((button) => {
  button.addEventListener('click', () => pick(button.dataset.themePick!));
});
document.querySelector('[data-theme-switch]')?.removeAttribute('hidden');
dark.addEventListener('change', show);
show();
