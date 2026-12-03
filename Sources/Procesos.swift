import AppKit
import Darwin

/// Una app (con todos sus procesos ayudantes) o un programa suelto, con lo que está gastando.
struct Grupo: Identifiable {
    let id: String            // ruta de la app o del programa
    let nombre: String
    let icono: NSImage
    let esApp: Bool
    var pids: [pid_t] = []
    /// Parte del total de la CPU del Mac, de 0 a 1 (todas las filas suman lo mismo que el gráfico de CPU).
    var cpu: Double = 0
    var memoria: UInt64 = 0
}

/// Lee la CPU y la memoria de los procesos de tu usuario y los agrupa por app.
@MainActor
final class LectorProcesos {
    private var previo: [pid_t: UInt64] = [:]   // tiempo de CPU en nanosegundos
    private var fechaPrevia: UInt64 = 0
    private var rutas: [pid_t: String] = [:]
    private var fichas: [String: (nombre: String, icono: NSImage, esApp: Bool)] = [:]
    private let nucleos = Double(ProcessInfo.processInfo.activeProcessorCount)
    private let escala: Double = {
        var t = mach_timebase_info_data_t()
        mach_timebase_info(&t)
        return Double(t.numer) / Double(t.denom)
    }()

    /// Olvida las medidas anteriores (al volver a abrir el panel tras un rato).
    func reiniciar() { previo = [:]; fechaPrevia = 0 }

    func leer() -> [Grupo] {
        let ahora = mach_absolute_time()
        let pared = fechaPrevia == 0 ? 0 : Double(ahora - fechaPrevia) * escala
        fechaPrevia = ahora

        var grupos: [String: Grupo] = [:]
        var actual: [pid_t: UInt64] = [:]
        for pid in todosLosPids() where pid > 0 {
            var r = rusage_info_v2()
            let ok = withUnsafeMutablePointer(to: &r) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
                }
            }
            guard ok == 0 else { continue }   // procesos de otros usuarios o del sistema: macOS no los deja ver
            let cpu = UInt64(Double(r.ri_user_time + r.ri_system_time) * escala)
            actual[pid] = cpu
            guard let ruta = ruta(de: pid) else { continue }
            let clave = claveDeGrupo(ruta)
            if grupos[clave] == nil {
                let f = ficha(clave: clave, ruta: ruta, pid: pid)
                grupos[clave] = Grupo(id: clave, nombre: f.nombre, icono: f.icono, esApp: f.esApp)
            }
            grupos[clave]!.pids.append(pid)
            grupos[clave]!.memoria += r.ri_phys_footprint
            if pared > 0, let antes = previo[pid], cpu >= antes {
                grupos[clave]!.cpu += Double(cpu - antes) / (pared * nucleos)
            }
        }
        previo = actual
        rutas = rutas.filter { actual[$0.key] != nil }
        return Array(grupos.values)
    }

    private func todosLosPids() -> [pid_t] {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(n) + 32)
        let leidos = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(leidos, 0))))
    }

    private func ruta(de pid: pid_t) -> String? {
        if let r = rutas[pid] { return r }
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return nil }
        let r = String(cString: buf)
        rutas[pid] = r
        return r
    }

    /// Los ayudantes de una app (por ejemplo «Google Chrome Helper») cuentan como la app.
    private func claveDeGrupo(_ ruta: String) -> String {
        if let r = ruta.range(of: ".app/") { return String(ruta[..<r.lowerBound]) + ".app" }
        return ruta
    }

    private func ficha(clave: String, ruta: String, pid: pid_t) -> (nombre: String, icono: NSImage, esApp: Bool) {
        if let f = fichas[clave] { return f }
        let esApp = clave.hasSuffix(".app")
        let nombre: String
        let icono: NSImage
        if esApp {
            nombre = (FileManager.default.displayName(atPath: clave) as NSString).deletingPathExtension
            icono = NSWorkspace.shared.icon(forFile: clave)
        } else {
            nombre = (ruta as NSString).lastPathComponent
            icono = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil) ?? NSImage()
        }
        let f = (nombre, icono, esApp)
        fichas[clave] = f
        return f
    }
}

/// Cerrar o forzar el cierre de un grupo.
@MainActor
enum Cierre {
    static func appsAbiertas(de g: Grupo) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == g.id }
    }

    static func esPulso(_ g: Grupo) -> Bool { g.id == Bundle.main.bundlePath || g.pids.contains(getpid()) }

    static func cerrar(_ g: Grupo) {
        let apps = appsAbiertas(de: g)
        if apps.isEmpty {
            for p in g.pids { kill(p, SIGTERM) }
        } else {
            apps.forEach { $0.terminate() }
        }
    }

    static func forzar(_ g: Grupo) {
        let a = NSAlert()
        a.messageText = "¿Forzar el cierre de «\(g.nombre)»?"
        a.informativeText = "Se cerrará al momento. Lo que no hayas guardado en esa app se perderá."
        a.alertStyle = .warning
        let b = a.addButton(withTitle: "Forzar cierre")
        b.hasDestructiveAction = true
        a.addButton(withTitle: "Cancelar")
        NSApp.activate()
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let apps = appsAbiertas(de: g)
        apps.forEach { $0.forceTerminate() }
        for p in g.pids { kill(p, SIGKILL) }
    }
}
