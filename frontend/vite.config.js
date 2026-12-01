import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [react()],
  server: {
    host: '127.0.0.1',
    port: 5173,
    allowedHosts: ['baffle-tarnish-pectin.ngrok-free.dev'],
    proxy: {
      '/api': 'http://localhost:4000',
    },
  },
})
