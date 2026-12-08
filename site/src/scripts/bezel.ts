// The bezel demo on the landing page: its V key walks back through the history, as the real one does. Without
// JavaScript the key is a picture of a key and the bezel shows the clipping the HTML has; the working button and
// its hint ship hidden. Not motion, so it works with "reduce motion" on as well — the text then simply changes.
import { gsap } from 'gsap';

interface Clip { app: string; text: string }

const bezel = document.getElementById('bezel')!;
const clips: Clip[] = JSON.parse(bezel.dataset.clips!);
const app = document.getElementById('bezel-app')!;
const pos = document.getElementById('bezel-pos')!;
const text = document.getElementById('bezel-text')!;
const dots = bezel.querySelectorAll<HTMLElement>('.bezel-dot');
const key = document.getElementById('key-v') as HTMLButtonElement;
const reduce = matchMedia('(prefers-reduced-motion: reduce)');

let index = Number(bezel.dataset.shown);
let roll: gsap.core.Timeline | undefined;

/** Shows clipping `i`. With motion, the old text rolls up and out and the new one comes in from below. */
export function show(i: number) {
  index = ((i % clips.length) + clips.length) % clips.length;
  const clip = clips[index];
  const swap = () => {
    app.textContent = clip.app;
    pos.textContent = `${index + 1} of ${clips.length}`;
    text.textContent = clip.text;
    dots.forEach((dot, d) => {
      dot.classList.toggle('bg-band-accent', d === index);
      dot.classList.toggle('bg-white/20', d !== index);
    });
  };
  // A tap during a roll finishes that roll first, so its clipping is never skipped half-drawn.
  roll?.progress(1).kill();
  roll = undefined;
  if (reduce.matches) return swap();
  roll = gsap
    .timeline()
    .to(text, { yPercent: -100, opacity: 0, duration: 0.09, ease: 'power1.in', onComplete: swap })
    // Not rendered until its turn: otherwise the text would vanish the moment the roll is created.
    .fromTo(text, { yPercent: 100, opacity: 0 }, { yPercent: 0, opacity: 1, duration: 0.09, ease: 'power1.out', immediateRender: false });
}

/** One tap of V: the next older clipping, as in the app. */
export const tap = () => show(index + 1);

document.getElementById('key-v-static')!.hidden = true;
document.getElementById('try')!.hidden = false;
key.hidden = false;
// Announced only once somebody taps: the scroll-triggered demo in motion.ts would otherwise be read out unasked.
key.addEventListener('click', () => bezel.setAttribute('aria-live', 'polite'), { once: true });
key.addEventListener('click', tap);
