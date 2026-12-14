export const metadata = { title: 'BookNook', description: 'Polyglot Docker lab' };

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <body style={{ fontFamily: 'system-ui, sans-serif', margin: 0, background: '#f6f7fb' }}>
        {children}
      </body>
    </html>
  );
}
