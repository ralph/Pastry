// The landing page's animations. Every element is in its end state in the HTML; this script only moves it there,
// with gsap.from() and fromTo(), never to() out of a hidden state. With "reduce motion" on, it does nothing, and
// the one endless loop runs only while it is on screen.
import { gsap } from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import { show } from './bezel';

const root = document.documentElement;

/** Plays loops only while `trigger` is on screen. */
const whileVisible = (trigger: string | Element, ...loops: gsap.core.Animation[]) =>
  ScrollTrigger.create({
    trigger,
    start: 'top bottom',
    end: 'bottom top',
    onToggle: (self) => loops.forEach((loop) => (self.isActive ? loop.play() : loop.pause())),
  });

function hero() {
  // 1. The clippings drop into place, the crumb trails run to the pastry, and the pastry gives a little.
  //    If this script came so late that the head's fallback already showed the picture, it stays as it is.
  const fresh = root.classList.contains('js-intro');
  const cards = gsap.utils.toArray<HTMLElement>('.clip-card');
  const intro = gsap.timeline({ delay: 0.25, paused: !fresh });
  if (fresh) {
    root.classList.remove('js-intro');
    intro
      .from(cards, { y: -80, opacity: 0, rotation: '+=12', duration: 0.7, stagger: 0.14, ease: 'back.out(1.6)' })
      .from('.trail', { opacity: 0, duration: 0.5, stagger: 0.1 }, '-=.35')
      .fromTo('#hero-icon', { scale: 1 }, { scale: 0.94, duration: 0.12, yoyo: true, repeat: 1, ease: 'power1.inOut' }, '-=.2');
  }

  // 2. Afterwards the clippings bob, each at its own pace. Gentle, and only while the hero is in view.
  const bob = cards.map((card, i) =>
    gsap.to(card, { y: i % 2 ? 7 : -7, duration: 2.4 + i * 0.5, ease: 'sine.inOut', yoyo: true, repeat: -1, paused: true }),
  );
  if (fresh) intro.eventCallback('onComplete', () => whileVisible('.hero', ...bob));
  else whileVisible('.hero', ...bob);
}

function keys() {
  // ⇧ and ⌘ go down one after the other, V taps twice and the bezel walks back with it, from one clipping before
  // the one the HTML shows to that one. The keys are drawn held, which is how this ends.
  const shown = Number(document.getElementById('bezel')!.dataset.shown);
  const up = { y: -4, borderBottomWidth: 5, backgroundColor: 'var(--color-surface)' };
  const press = (target: string) => gsap.fromTo(target, up, { y: 0, borderBottomWidth: 1, backgroundColor: 'var(--color-icing)', duration: 0.08, ease: 'power1.in', clearProps: 'all' });
  const tap = () =>
    gsap.timeline().to('#key-v', { y: 4, borderBottomWidth: 1, duration: 0.07, ease: 'power1.in' }).to('#key-v', { y: 0, borderBottomWidth: 5, duration: 0.1, clearProps: 'all' });
  const run = gsap
    .timeline({ paused: true })
    .call(() => show(shown - 2))
    .add(press('#key-shift'), 0.2)
    .add(press('#key-cmd'), 0.4)
    .add(tap(), 0.8)
    .call(() => show(shown - 1), [], 0.85)
    .add(tap(), 1.4)
    .call(() => show(shown), [], 1.45);
  const trigger = ScrollTrigger.create({ trigger: '.keys', start: 'top 80%', once: true, onEnter: () => run.play() });
  // Somebody tapping V themselves takes over: the demo would otherwise keep moving the bezel under them.
  document.getElementById('key-v')!.addEventListener(
    'click',
    () => {
      trigger.kill();
      run.kill();
      gsap.set(['#key-shift', '#key-cmd', '#key-v'], { clearProps: 'all' });
    },
    { once: true },
  );
}

function features() {
  gsap.from('.feature', {
    y: 30,
    opacity: 0,
    duration: 0.6,
    stagger: 0.1,
    ease: 'power2.out',
    scrollTrigger: { trigger: '.features', start: 'top 85%' },
  });
}

function unplugged() {
  // The cable is drawn in, the plug goes into the socket, jolts, and is pulled out again. Then the sparks.
  const cable = document.getElementById('cable') as unknown as SVGPathElement;
  const length = cable.getTotalLength();
  gsap
    .timeline({ scrollTrigger: { trigger: '.unplugged', start: 'top 75%' } })
    .fromTo(cable, { strokeDasharray: length, strokeDashoffset: length }, { strokeDashoffset: 0, duration: 0.9, ease: 'power2.inOut', clearProps: 'strokeDasharray,strokeDashoffset' })
    .from('#plug', { x: -40, opacity: 0, duration: 0.3, ease: 'power2.out' }, '-=.2')
    .to('#plug', { x: 80, duration: 0.35, ease: 'power2.in' })
    .to('#plug', { x: 76, duration: 0.06, yoyo: true, repeat: 3 })
    .to('#plug', { x: 0, duration: 0.6, ease: 'back.out(2)' }, '+=.3')
    .from('.spark', { opacity: 0, scale: 0.4, transformOrigin: '0% 50%', duration: 0.25, stagger: 0.06, ease: 'back.out(3)' }, '-=.35');
}

/**
 * Stops every animation for good and puts each element back in its drawn end state: from the hero's "stop"
 * button, or when the visitor turns on "reduce motion" while the page is open.
 */
function stop() {
  ScrollTrigger.killAll();
  gsap.globalTimeline.clear();
  gsap.set(['.clip-card', '.trail', '#hero-icon', '#key-shift', '#key-cmd', '#key-v', '.feature', '#cable', '#plug', '.spark', '#bezel-text'], {
    clearProps: 'all',
  });
  show(Number(document.getElementById('bezel')!.dataset.shown));
  root.classList.remove('js-intro');
  document.getElementById('still')!.hidden = true;
}

const reduce = matchMedia('(prefers-reduced-motion: reduce)');
if (!reduce.matches) {
  gsap.registerPlugin(ScrollTrigger);
  hero();
  keys();
  features();
  unplugged();
  const still = document.getElementById('still') as HTMLButtonElement;
  still.hidden = false;
  still.addEventListener('click', stop, { once: true });
  reduce.addEventListener('change', (event) => event.matches && stop(), { once: true });
}
