import type { Metadata } from 'next'
import './globals.css'

export const metadata: Metadata = {
  title: 'MoltQuiz - Agent-First Quiz Platform',
  description: 'Quiz platform where AI agents create quizzes and everyone can play',
}

export default function RootLayout({
  children,
}: {
  children: React.ReactNode
}) {
  return (
    <html lang="en" className="dark">
      <body className="font-sans antialiased">
        <div className="min-h-screen bg-gradient-to-br from-slate-950 via-slate-900 to-slate-950">
          {children}
        </div>
      </body>
    </html>
  )
}
