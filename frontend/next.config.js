// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

const { withSentryConfig } = require("@sentry/nextjs/config");








const withPWA = require("@ducanh2912/next-pwa").default({
  dest: "public",
  cacheOnFrontEndNav: true,
  aggressiveFrontEndNavCaching: true,
  reloadOnOnline: true,
  swcMinify: true,
  disable: process.env.NODE_ENV === "development",
  workboxOptions: {
    disableDevLogs: true,




    skipWaiting: true,
    clientsClaim: true,
    cleanupOutdatedCaches: true,
    runtimeCaching: [
      {
        urlPattern: /^https:\/\/(?:[a-d]\.basemaps\.cartocdn\.com)\/.*/i,
        handler: 'CacheFirst',
        options: {
          cacheName: 'map-tiles',
          expiration: { maxEntries: 500, maxAgeSeconds: 7 * 24 * 60 * 60 },
        },
      },
      {
        urlPattern: /\/api\/(map|wifi|stem|library|career|scholarships)/i,
        handler: 'NetworkFirst',
        options: {
          cacheName: 'api-cache',
          expiration: { maxEntries: 100, maxAgeSeconds: 24 * 60 * 60 },
          networkTimeoutSeconds: 10,
        },
      },
      {


        urlPattern: /\/api\/offline\/tutor/i,
        handler: 'NetworkFirst',
        options: {
          cacheName: 'offline-tutor-cache',
          expiration: { maxEntries: 50, maxAgeSeconds: 60 * 60 },
          networkTimeoutSeconds: 10,
        },
      },
      {
        urlPattern: /\.(?:png|jpg|jpeg|svg|webp|gif|ico)$/i,
        handler: 'CacheFirst',
        options: {
          cacheName: 'static-images',
          expiration: { maxEntries: 200, maxAgeSeconds: 30 * 24 * 60 * 60 },
        },
      }
    ],
  },
});


const nextConfig = {
  images: {
    formats: ['image/avif', 'image/webp'],
    remotePatterns: [
      {
        protocol: 'https',
        hostname: '**',
      },
    ],
  },
  compiler: {
    removeConsole: process.env.NODE_ENV === 'production',
  },



  async redirects() {
    return [
      {
        source: '/dashboard/saved',
        destination: '/dashboard#da-luu',
        permanent: false,
      },
      {
        source: '/storage',
        destination: '/dashboard#luu-tru',
        permanent: false,
      },
      {
        source: '/certificates',
        destination: '/dashboard#chung-chi',
        permanent: false,
      },
      {
        source: '/notifications',
        destination: '/dashboard#thong-bao',
        permanent: false,
      },
      {
        source: '/marketplace/books',
        destination: '/marketplace?category=book',
        permanent: false,
      },
      { source: '/ai-agent', destination: '/map', permanent: false },
      { source: '/learn', destination: '/scholarships', permanent: false },
      { source: '/ai', destination: '/ai-chat', permanent: false },
      { source: '/contribute', destination: '/impact-match', permanent: false },
      { source: '/wifi', destination: '/map?tool=wifi', permanent: false },
      { source: '/green', destination: '/map?tool=green', permanent: false },
      { source: '/learning-spaces', destination: '/map?tool=learning-space', permanent: false },
      { source: '/stem', destination: '/map?tool=stem', permanent: false },
      { source: '/summer', destination: '/map?tool=summer', permanent: false },
      { source: '/donate', destination: '/map?tool=donate', permanent: false },
      { source: '/marketplace', destination: '/map?tool=market', permanent: false },
      { source: '/voice-search', destination: '/map', permanent: false },
      { source: '/talk2map', destination: '/map', permanent: false },
      { source: '/climate-guardian', destination: '/map?tool=climate', permanent: false },
      { source: '/map/data-hunter', destination: '/map', permanent: false },
      { source: '/map/gap-predictor', destination: '/map', permanent: false },
      { source: '/map/geo-vision', destination: '/map', permanent: false },
      { source: '/map/resource-optimizer', destination: '/map', permanent: false },
      { source: '/map/survey-planner', destination: '/map', permanent: false },
      { source: '/analytics', destination: '/analytics/trends', permanent: false },
      { source: '/auth', destination: '/auth/login', permanent: false },
    ];
  },






  // CSP: skipped (Leaflet CARTO CDN tiles, Google GIS script and Next.js inline hydration scripts would break); audit-safe headers below only.
  async headers() {
    return [
      {
        source: '/:path*',
        headers: [
          { key: 'X-Content-Type-Options', value: 'nosniff' },
          { key: 'X-Frame-Options', value: 'SAMEORIGIN' },
          { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
          { key: 'Permissions-Policy', value: 'camera=(), microphone=(self), geolocation=(self)' },
          { key: 'Strict-Transport-Security', value: 'max-age=31536000; includeSubDomains' },
          { key: 'X-Permitted-Cross-Domain-Policies', value: 'none' },
        ],
      },
    ];
  },


  async rewrites() {



    const backendUrl = (process.env.BACKEND_URL || 'http://127.0.0.1:3000').replace(/\/$/, '');
    return [
      {







        source: '/api/:path((?!ai/chat|ai/chat-stream|ai/agent/chat|ai/agent/chat-stream|ai/history|ai/learning-path|ai/search|ai/analytics|ai/pdf-transcript|gamification|offline/tutor|offline/status|config$|notifications/subscribe).*)',
        destination: `${backendUrl}/api/:path`,
      },
    ];
  },
};

const baseConfig = withPWA(nextConfig);






module.exports = process.env.NEXT_PUBLIC_SENTRY_DSN
  ? withSentryConfig(
      baseConfig,
      {
        silent: true,
        org: "edumap",
        project: "frontend",
      },
      {
        widenClientFileUpload: true,
        transpileClientSDK: true,
        tunnelRoute: "/monitoring",
        hideSourceMaps: true,
        disableLogger: true,
      }
    )
  : baseConfig;
