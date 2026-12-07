import { motion } from 'framer-motion'
import {
  Layers3,
  CheckCircle2,
  ShieldCheck,
  LayoutDashboard,
  Server,
} from 'lucide-react'

const technologies = [
  'React',
  'TypeScript',
  'Vite',
  'Tailwind CSS',
  'Framer Motion',
  'Lucide React',
  'Recharts',
  'Axios',
  'React Router',
]

function App() {
  return (
    <main className="min-h-screen bg-surface flex items-center justify-center p-6">

      <motion.div
        initial={{ opacity: 0, y: 24 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.5 }}
        className="w-full max-w-2xl rounded-3xl border border-divider bg-white p-8 shadow-sm sm:p-12"
      >

        <div className="flex items-center gap-4">

          <div className="flex h-16 w-16 items-center justify-center rounded-2xl bg-primary text-white">
            <Layers3 size={32} />
          </div>

          <div>
            <h1 className="text-3xl font-bold text-heading">
              SkillSync
            </h1>

            <p className="text-muted">
              Administration Portal
            </p>
          </div>

        </div>

        <div className="mt-8 rounded-xl bg-green-50 p-4 flex items-center gap-3 text-success">
          <CheckCircle2 size={22} />

          <span className="font-semibold">
            Dashboard environment initialized
          </span>
        </div>

        <h2 className="mt-8 text-lg font-semibold">
          Technology Stack
        </h2>

        <div className="mt-4 flex flex-wrap gap-2">

          {technologies.map((technology, index) => (
            <motion.span
              key={technology}
              initial={{ opacity: 0, scale: 0.9 }}
              animate={{ opacity: 1, scale: 1 }}
              transition={{ delay: index * 0.05 }}
              className="rounded-lg bg-blue-50 px-3 py-2 text-sm font-medium text-primary"
            >
              {technology}
            </motion.span>
          ))}

        </div>

        <div className="mt-8 grid gap-3 sm:grid-cols-3">

          {[
            {
              icon: ShieldCheck,
              label: 'Admin Authentication',
            },
            {
              icon: LayoutDashboard,
              label: 'Dashboard Analytics',
            },
            {
              icon: Server,
              label: 'Backend Integration',
            },
          ].map(({ icon: Icon, label }) => (

            <div
              key={label}
              className="rounded-xl border border-divider p-4"
            >
              <Icon className="text-primary" size={24} />

              <p className="mt-3 text-sm font-semibold">
                {label}
              </p>

              <p className="mt-1 text-xs text-muted">
                Planned
              </p>
            </div>

          ))}

        </div>

        <p className="mt-8 text-center text-xs text-muted">
          SkillSync — Productive Collaboration & Partner Finding Platform
        </p>

      </motion.div>

    </main>
  )
}

export default App