import AppKit
import UserNotifications

/// Avisa con una notificación cuando algo va mal: CPU al máximo un buen rato, memoria al límite,
/// disco casi lleno o batería baja. Cada aviso se repite como mucho cada cierto tiempo.
@MainActor
final class Avisos: NSObject, UNUserNotificationCenterDelegate {
    static let compartido = Avisos()

    private var cpuAltaDesde: Date?
    private var memoriaCriticaDesde: Date?
    private var ultimo: [String: Date] = [:]
    private var bateriaAvisada = false
    private var buscandoCulpable = false

    /// Minutos seguidos con la CPU por encima del 85 % antes de avisar.
    private let minutosCPU: TimeInterval = 3

    func preparar() {
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        pedirPermisoSiHaceFalta()
    }

    /// macOS pregunta una sola vez si Pulso puede mostrar notificaciones.
    func pedirPermisoSiHaceFalta() {
        let m = Modelo.compartido
        guard m.avisoCPU || m.avisoMemoria || m.avisoDisco || m.avisoBateria else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func revisar(_ l: Lectura) {
        let m = Modelo.compartido
        let ahora = l.fecha

        // CPU al máximo durante varios minutos.
        if m.avisoCPU, l.cpu >= 0.85 {
            let desde = cpuAltaDesde ?? ahora
            cpuAltaDesde = desde
            if ahora.timeIntervalSince(desde) >= minutosCPU * 60, puede("cpu", cada: 30 * 60) {
                cpuAltaDesde = nil
                avisarCPU(porcentaje: l.cpu)
            }
        } else {
            cpuAltaDesde = nil
        }

        // Memoria en presión crítica medio minuto seguido.
        if m.avisoMemoria, l.presion == .critica {
            let desde = memoriaCriticaDesde ?? ahora
            memoriaCriticaDesde = desde
            if ahora.timeIntervalSince(desde) >= 30, puede("memoria", cada: 30 * 60) {
                memoriaCriticaDesde = nil
                let g = culpable(porCPU: false, grupos: LectorProcesos().leer())
                enviar("memoria", "La memoria está al límite",
                       g.map { "Lo que más usa: \($0.nombre) (\(bytes($0.memoria))). Cerrar alguna app hará que todo vaya más rápido." }
                       ?? "Cerrar alguna app hará que todo vaya más rápido.")
            }
        } else {
            memoriaCriticaDesde = nil
        }

        // Disco casi lleno: menos de 10 GB o menos del 5 %.
        if m.avisoDisco, l.discoTotal > 0,
           l.discoLibre < 10_000_000_000 || Double(l.discoLibre) / Double(l.discoTotal) < 0.05,
           puede("disco", cada: 6 * 3600) {
            enviar("disco", "El disco está casi lleno",
                   "Quedan \(espacio(l.discoLibre)) libres. Con poco espacio, el Mac va más lento y puede fallar al actualizar.")
        }

        // Batería baja (una vez por descarga).
        if let b = l.bateria {
            if b.enchufado || b.porcentaje > 25 { bateriaAvisada = false }
            if m.avisoBateria, !b.enchufado, b.porcentaje <= 15, !bateriaAvisada {
                bateriaAvisada = true
                enviar("bateria", "Batería baja: \(b.porcentaje) %",
                       b.minutos.map { "Quedan unos \(duracion(Double($0) * 60)). Conecta el cargador." } ?? "Conecta el cargador.")
            }
        }
    }

    private func puede(_ clave: String, cada: TimeInterval) -> Bool {
        if let u = ultimo[clave], Date().timeIntervalSince(u) < cada { return false }
        return true
    }

    /// Para saber qué app gasta la CPU hacen falta dos lecturas separadas un momento.
    private func avisarCPU(porcentaje cpu: Double) {
        guard !buscandoCulpable else { return }
        buscandoCulpable = true
        ultimo["cpu"] = Date()
        let lector = LectorProcesos()
        _ = lector.leer()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
            buscandoCulpable = false
            let g = culpable(porCPU: true, grupos: lector.leer())
            enviar("cpu", "El Mac lleva \(Int(minutosCPU)) minutos al \(porcentaje(cpu)) de CPU",
                   g.map { "Lo que más gasta: \($0.nombre) (\(porcentaje($0.cpu)) de CPU). Abre Pulso para cerrarla si no la necesitas." }
                   ?? "Abre Pulso para ver qué lo está usando.")
        }
    }

    private func culpable(porCPU: Bool, grupos: [Grupo]) -> Grupo? {
        grupos.filter { !Cierre.esPulso($0) }
            .max { porCPU ? $0.cpu < $1.cpu : $0.memoria < $1.memoria }
    }

    private func enviar(_ clave: String, _ titulo: String, _ texto: String) {
        ultimo[clave] = Date()
        let c = UNMutableNotificationContent()
        c.title = titulo
        c.body = texto
        c.sound = .default
        let p = UNNotificationRequest(identifier: "pulso.\(clave)", content: c, trigger: nil)
        UNUserNotificationCenter.current().add(p)
    }

    // Al pulsar la notificación se abre el panel de Pulso.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { (NSApp.delegate as? Delegado)?.abrir() }
            completionHandler()
        }
    }

    // También se muestran si Pulso está delante.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
