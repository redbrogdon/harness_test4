// Canonical React + TypeScript Flat ESLint Configuration
// Posture: Balanced + Strict-Types (Two-Speed Linter Discipline)
//
// - Errors (`no-explicit-any`, React Rules of Hooks) fail immediately.
// - Warnings (explicit boundary return types, TSDoc on exported APIs) stay
//   non-blocking during local exploratory edits (`npm run lint`) and become hard
//   gates at pre-merge (Gate 3) & CI (`npm run lint:strict` -> `--max-warnings=0`).

import js from '@eslint/js';
import globals from 'globals';
import jsdoc from 'eslint-plugin-jsdoc';
import reactHooks from 'eslint-plugin-react-hooks';
import tseslint from 'typescript-eslint';

export default tseslint.config(
  {
    ignores: [
      'dist/**',
      '.next/**',
      'out/**',
      'coverage/**',
      'node_modules/**',
      'next-env.d.ts',
    ],
  },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    files: ['**/*.{ts,tsx}'],
    languageOptions: {
      ecmaVersion: 2022,
      globals: {
        ...globals.browser,
        ...globals.node,
      },
    },
    plugins: {
      'react-hooks': reactHooks,
      jsdoc,
    },
    rules: {
      ...reactHooks.configs.recommended.rules,

      // Hard safety rules: never allow untyped `any` or unused dead variables.
      '@typescript-eslint/no-explicit-any': 'error',
      '@typescript-eslint/no-unused-vars': [
        'error',
        { argsIgnorePattern: '^_', varsIgnorePattern: '^_' },
      ],
      '@typescript-eslint/consistent-type-imports': [
        'warn',
        { prefer: 'type-imports' },
      ],

      // Two-speed boundary & TSDoc warnings (hard-enforced via --max-warnings=0 at Gate 3).
      '@typescript-eslint/explicit-module-boundary-types': 'warn',
      'jsdoc/require-jsdoc': [
        'warn',
        {
          publicOnly: true,
          require: {
            FunctionDeclaration: true,
            ClassDeclaration: true,
            ArrowFunctionExpression: false,
          },
          contexts: ['ExportNamedDeclaration > VariableDeclaration'],
        },
      ],
    },
  },
  {
    files: ['**/*.test.{ts,tsx}', '**/*.spec.{ts,tsx}'],
    rules: {
      'jsdoc/require-jsdoc': 'off',
      '@typescript-eslint/explicit-module-boundary-types': 'off',
    },
  },
);
