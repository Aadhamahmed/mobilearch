import { definePreset } from '@primeuix/themes';
import Aura from '@primeuix/themes/aura';

/// نفس primaryColor في تطبيق التابلت (0xFF03416A).
export const ArchivePreset = definePreset(Aura, {
  semantic: {
    primary: {
      50: '#e8f1f7',
      100: '#c5dcec',
      200: '#9ec4de',
      300: '#76abcf',
      400: '#4d8cb8',
      500: '#2a6d96',
      600: '#1a5880',
      700: '#03416a',
      800: '#023452',
      900: '#02253b',
      950: '#011624',
    },
    colorScheme: {
      light: {
        primary: {
          color: '{primary.700}',
          inverseColor: '#ffffff',
          hoverColor: '{primary.800}',
          activeColor: '{primary.900}',
        },
      },
      dark: {
        primary: {
          color: '{primary.400}',
          inverseColor: '{surface.950}',
          hoverColor: '{primary.300}',
          activeColor: '{primary.200}',
        },
      },
    },
  },
});
