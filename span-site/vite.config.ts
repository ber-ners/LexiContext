import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { defineConfig, Plugin } from 'vite';
import react from '@vitejs/plugin-react';

const SCREENSHOT_MIME: Record<string, string> = {
  '.avif': 'image/avif',
  '.webp': 'image/webp',
  '.png': 'image/png',
};

/**
 * Standalone builds must be a single HTML file. Public screenshots are copied
 * next to dist/index.html by Vite, so inline them as data URIs and drop the
 * emitted copies. Hosted builds leave them as ordinary responsive assets.
 */
function inlineScreenshots(publicDir: string): Plugin {
  return {
    name: 'span-inline-screenshots',
    enforce: 'post',
    generateBundle(_options, bundle) {
      const htmlAsset = bundle['index.html'];
      if (!htmlAsset || htmlAsset.type !== 'asset' || typeof htmlAsset.source !== 'string') {
        return;
      }
      let html = htmlAsset.source;
      html = html.replace(/(\.{0,2}\/)?screenshots\/[\w-]+\.(?:avif|webp|png)/g, (match) => {
        const file = match.replace(/^(\.{0,2}\/)?/, '');
        const ext = file.slice(file.lastIndexOf('.'));
        try {
          const bytes = readFileSync(resolve(publicDir, file));
          return `data:${SCREENSHOT_MIME[ext] ?? 'image/png'};base64,${bytes.toString('base64')}`;
        } catch {
          return match;
        }
      });
      htmlAsset.source = html;
    },
  };
}

/** Inline JS/CSS into index.html for file:// and simple static hosting. */
function singleFileStandalone(): Plugin {
  return {
    name: 'span-single-file-standalone',
    enforce: 'post',
    generateBundle(_options, bundle) {
      let jsCode = '';
      let cssCode = '';
      const toDelete: string[] = [];

      for (const [fileName, chunk] of Object.entries(bundle)) {
        if (chunk.type === 'chunk' && chunk.isEntry) {
          jsCode += chunk.code;
          toDelete.push(fileName);
        } else if (chunk.type === 'asset' && fileName.endsWith('.css')) {
          cssCode += typeof chunk.source === 'string' ? chunk.source : '';
          toDelete.push(fileName);
        }
      }

      for (const fileName of toDelete) {
        delete bundle[fileName];
      }

      const htmlAsset = bundle['index.html'];
      if (htmlAsset && htmlAsset.type === 'asset' && typeof htmlAsset.source === 'string') {
        let html = htmlAsset.source;
        // Strip Vite's external module script & stylesheet tags that fail under file://
        html = html.replace(/<script[^>]*type="module"[^>]*><\/script>\s*/gi, '');
        html = html.replace(/<link[^>]*rel="stylesheet"[^>]*>\s*/gi, '');
        // Inline CSS in <head> (use function replacement so '$' in CSS/JS is never interpreted as a replace pattern)
        html = html.replace('</head>', () => `  <style>\n${cssCode}\n  </style>\n</head>`);
        // Inline classic IIFE script at the end of <body> (safe for file:// & HTTP)
        const safeJs = jsCode.replace(/<\/script/gi, '<\\/script');
        html = html.replace('</body>', () => `  <script>\n${safeJs}\n  </script>\n</body>`);
        htmlAsset.source = html;
      }
    },
  };
}

export default defineConfig(({ mode }) => {
  const standalone =
    mode === 'standalone' || process.env.VITE_BUILD_MODE === 'standalone';

  return {
    plugins: standalone
      ? [react(), singleFileStandalone(), inlineScreenshots('public')]
      : [react()],
    base: './',
    build: {
      // Standalone inlines screenshots; the hosted build copies them as assets.
      copyPublicDir: !standalone,
      ...(standalone
        ? {
            cssCodeSplit: false,
            rollupOptions: {
              output: {
                format: 'iife',
                inlineDynamicImports: true,
              },
            },
          }
        : {
            // Clean hosted build: hashed, code-split JS and extracted CSS.
            target: 'es2022',
            rollupOptions: {
              output: {
                entryFileNames: 'assets/[name]-[hash].js',
                chunkFileNames: 'assets/[name]-[hash].js',
                assetFileNames: 'assets/[name]-[hash][extname]',
              },
            },
          }),
    },
  };
});
