import { readdir, readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath, URL } from 'node:url';
import { defineConfig, loadEnv } from 'vite';
import vue from '@vitejs/plugin-vue';
import tailwindcss from '@tailwindcss/vite';

const DEFAULT_PROXY_TARGET =
  'https://milplatform.army.mil/ArchiveApi/api/ArchiveMobile';

/*
 * pdfjs يحمّل هذه الملفات وقت التشغيل لا وقت البناء، فلا تدخل في الحزمة:
 *
 * - cmaps          خرائط ترميز Adobe — بدونها الخطوط العربية بترميز CID
 *                  تظهر حروفاً مفكوكة ومبعترة.
 * - standard_fonts بدائل الخطوط غير المُضمَّنة في الملف.
 * - wasm           فك ضغط JBIG2 و JPEG2000 — يهم المكاتبات الممسوحة ضوئياً.
 * - iccs           ملفات ألوان ICC.
 *
 * الشبكة مغلقة فلا يصح تحميلها من CDN. هذه الإضافة تخدمها محلياً على /pdfjs/
 * بنفس المسار في التطوير والإنتاج، وتقرأها من الحزمة المثبَّتة فلا تتقادم
 * عند ترقية pdfjs.
 */
const PDFJS_ASSET_DIRS = ['cmaps', 'standard_fonts', 'wasm', 'iccs'];
const PDFJS_MOUNT = '/pdfjs';

const MIME_TYPES = {
  '.bcmap': 'application/octet-stream',
  '.pfb': 'application/octet-stream',
  '.ttf': 'font/ttf',
  '.wasm': 'application/wasm',
  '.icc': 'application/vnd.iccprofile',
  '.js': 'text/javascript',
};

function pdfjsAssets() {
  const root = fileURLToPath(
    new URL('./node_modules/pdfjs-dist/', import.meta.url),
  );

  async function walk(dir) {
    const entries = await readdir(path.join(root, dir), {
      withFileTypes: true,
      recursive: true,
    });
    return entries
      .filter((entry) => entry.isFile())
      .map((entry) => path.relative(root, path.join(entry.parentPath, entry.name)));
  }

  return {
    name: 'pdfjs-runtime-assets',

    configureServer(server) {
      server.middlewares.use(PDFJS_MOUNT, async (req, res, next) => {
        const relative = decodeURIComponent(
          (req.url ?? '').split('?')[0],
        ).replace(/^\/+/, '');

        const target = path.resolve(root, relative);
        // يمنع الخروج من مجلد الحزمة عبر مسار مثل ../../
        if (!target.startsWith(root)) return next();

        try {
          const body = await readFile(target);
          res.setHeader(
            'Content-Type',
            MIME_TYPES[path.extname(target)] ?? 'application/octet-stream',
          );
          res.end(body);
        } catch {
          next();
        }
      });
    },

    async generateBundle() {
      for (const dir of PDFJS_ASSET_DIRS) {
        for (const relative of await walk(dir)) {
          this.emitFile({
            type: 'asset',
            fileName: `pdfjs/${relative.split(path.sep).join('/')}`,
            source: await readFile(path.join(root, relative)),
          });
        }
      }
    },
  };
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');
  const baseUrl = env.VITE_API_BASE_URL || '/api/';
  const target = (env.VITE_API_PROXY_TARGET || DEFAULT_PROXY_TARGET).replace(
    /\/+$/,
    '',
  );

  // النداء المباشر (baseURL مطلق) مش محتاج proxy.
  const isRelativeBase = !/^https?:\/\//i.test(baseUrl);
  const prefix = `/${baseUrl.replace(/^\/+|\/+$/g, '')}`;

  return {
    plugins: [vue(), tailwindcss(), pdfjsAssets()],
    resolve: {
      alias: {
        '@': fileURLToPath(new URL('./src', import.meta.url)),
      },
    },
    server: {
      port: 5173,
      strictPort: true,
      host: true,
      proxy: isRelativeBase
        ? {
            [prefix]: {
              target,
              changeOrigin: true,
              // شهادة السيرفر موقّعة من CA داخلي غير موثوق في المتصفح.
              secure: false,
              rewrite: (path) => path.slice(prefix.length),
              configure: (proxy) => {
                proxy.on('error', (err, req) => {
                  console.error(
                    `[proxy] فشل ${req.method} ${req.url} → ${target}: ${err.message}`,
                  );
                });
                proxy.on('proxyRes', (proxyRes, req) => {
                  console.log(
                    `[proxy] ${req.method} ${req.url} → ${proxyRes.statusCode}`,
                  );
                });
              },
            },
          }
        : undefined,
    },
  };
});
