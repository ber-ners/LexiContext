import { useEffect } from 'react';

/**
 * Keeps the sticky header elevation and a single, quiet one-time reveal.
 * No scroll-progress indicator, parallax tilt, blur or staggered motion.
 */
export function useScrollEffects(): void {
  useEffect(() => {
    const header = document.querySelector<HTMLElement>('.site-header');
    const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    let rafId = 0;
    const update = () => {
      rafId = 0;
      const scrollTop = window.scrollY || window.pageYOffset || 0;
      header?.classList.toggle('is-scrolled', scrollTop > 12);
    };
    const onScroll = () => {
      if (!rafId) rafId = window.requestAnimationFrame(update);
    };

    update();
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
      document.querySelectorAll<HTMLElement>('.section-head, .bento-card, .principle, .download-panel, .faq-intro')
    );
    targets.forEach((el) => el.classList.add('reveal'));

    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting) {
            entry.target.classList.add('revealed');
            observer.unobserve(entry.target);
          }
        }
      },
      { threshold: 0.08, rootMargin: '0px 0px -24px 0px' }
    );
    targets.forEach((el) => observer.observe(el));

    return () => {
      observer.disconnect();
      targets.forEach((el) => {
        el.classList.remove('reveal', 'revealed');
      });
      header?.classList.remove('is-scrolled');
      if (rafId) window.cancelAnimationFrame(rafId);
      window.removeEventListener('scroll', onScroll);
      window.removeEventListener('resize', onScroll);
    };
  }, []);
}
