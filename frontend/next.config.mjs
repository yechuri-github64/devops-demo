/** @type {import('next').NextConfig} */
const nextConfig = {
  // "standalone" makes `next build` write .next/standalone/: a tiny server.js plus ONLY
  // the node_modules files the app really needs. Perfect for a small Docker image.
  output: 'standalone',
};

export default nextConfig;
