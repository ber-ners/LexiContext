import { useEffect } from 'react';

/**
 * Coordinates scroll-linked parallax/3D tilt, sticky header elevation,
 * top scroll-progress indicator, and bidirectional staggered scroll reveals.
 */
export function useScrollEffects(): void {
  useEffect(() => {
    const root = document.documentElement;
    const header = document.querySelector<HTMLElement>('.header');
    const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    let rafId = 0;
    const updateScrollVars = () => {
      rafId = 0;
      const scrollTop = window.scrollY || window.pageYOffset || 0;
      const docHeight = document.documentElement.scrollHeight - window.innerHeight;
      const progress = docHeight > 0 ? Math.min(1, Math.max(0, scrollTop / docHeight)) : 0;
      root.style.setProperty('--scroll-progress', progress.toFixed(4));

      if (header) {
        header.classList.toggle('is-scrolled', scrollTop > 24);
      }

      if (!reduceMotion) {
        const heroRatio = Math.min(1, Math.max(0, scrollTop / 520));
        const shift = heroRatio * 26;
        const tilt = (1 - heroRatio) * 1.4;
        const scale = 1 - heroRatio * 0.025;
        root.style.setProperty('--hero-parallax', `${shift.toFixed(1)}px`);
        root.style.setProperty('--hero-tilt', `${tilt.toFixed(2)}deg`);
        root.style.setProperty('--hero-scale', scale.toFixed(4));
      }
    };

    const onScroll = () => {
      if (!rafId) {
        rafId = window.requestAnimationFrame(updateScrollVars);
      }
    };

    updateScrollVars();
    window.addEventListener('scroll', onScroll, { passive: true });
    window.addEventListener('resize', onScroll, { passive: true });

    if (reduceMotion || typeof IntersectionObserver === 'undefined') {
      return () => {
        if (rafId) window.cancelAnimationFrame(rafId);
        window.removeEventListener('scroll', onScroll);
        window.removeEventListener('resize', onScroll);
      };
    }

    const targets = Array.from(
      document.querySelectorAll<HTMLElement>(
        'main > section:not(:first-child), .section-head-split, .gallery-card, .step-card, .whatsnew-card, .faq-item, .privacy-card, .stats-panel, .today-hero-card, .download-panel'
      )
    );

    targets.forEach((el, idx) => {
      el.classList.add('scroll-reveal');
      if (!el.matches('section')) {
        const stagger = (idx % 4) * 70;
        el.style.setProperty('--reveal-delay', `${stagger}ms`);
      }
    });

    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-revealed');
          } else {
            entry.target.classList.remove('is-revealed');
          }
        }
      },
      {
        threshold: 0.06,
        rootMargin: '-10px 0px -10px 0px',
      }
    );

    targets.forEach((el) => observer.observe(el));

    return () => {
      observer.disconnect();
      targets.forEach((el) => {
        el.classList.remove('scroll-reveal', 'is-revealed');
        el.style.removeProperty('--reveal-delay');
      });
      header?.classList.remove('is-scrolled');
      if (rafId) window.cancelAnimationFrame(rafId);
      window.removeEventListener('scroll', onScroll);
      window.removeEventListener('resize', onScroll);
    };
  }, []);
}
