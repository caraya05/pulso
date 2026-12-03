import AppKit
import ServiceManagement

enum Rango: Int, CaseIterable, Identifiable {
    case minuto = 60, diez = 600, hora = 3600
    var id: Int { rawValue }
    var texto: String {
        switch self {
        case .minuto: "1 min"
        case .diez: "10 min"
        case .hora: "1 hora"
        }
    }
}

enum Orden: String, CaseIterable, Identifiable {
    case cpu = "CPU", memoria = "Memoria"
    var id: String { rawValue }
}

/// El estado de la app: la última lectura, la última hora de historial y lo que más gasta.
@MainActor
final class Modelo: ObservableObject {
    static let compartido = Modelo()

    @Published private(set) var lectura = Lectura()
    @Published private(set) var historial: [Lectura] = []
    @Published private(set) var grupos: [Grupo] = []
    @Published var rango: Rango = .minuto
    @Published var orden: Orden = .cpu
    @Published var viendoAjustes = false

    // Ajustes (se guardan solos)
    @Published var barraCPU: Bool { didSet { guardar(barraCPU, "barraCPU") } }
    @Published var barraMemoria: Bool { didSet { guardar(barraMemoria, "barraMemoria") } }
    @Published var barraRed: Bool { didSet { guardar(barraRed, "barraRed") } }
    @Published var barraDisco: Bool { didSet { guardar(barraDisco, "barraDisco") } }
    @Published var intervalo: Double {
        didSet { UserDefaults.standard.set(intervalo, forKey: "intervalo"); programar() }
    }
    @Published var alIniciarSesion: Bool = SMAppService.mainApp.status == .enabled

    /// Se llama en cada lectura, para repintar la barra de menús.
    var alCambiar: (() -> Void)?

    /// El panel está a la vista: solo entonces se miran los procesos, para gastar lo mínimo.
    var panelAbierto = false {
        didSet {
            guard panelAbierto != oldValue else { return }
            if panelAbierto { empezarProcesos() }
        }
    }

    private let medidor = Medidor()
    private let lectorProcesos = LectorProcesos()
    private var temporizador: Timer?
    private var ultimaLecturaProcesos = Date.distantPast

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["barraCPU": true, "barraMemoria": true, "barraRed": false, "barraDisco": false,
                              "intervalo": 2.0])
        barraCPU = d.bool(forKey: "barraCPU")
        barraMemoria = d.bool(forKey: "barraMemoria")
        barraRed = d.bool(forKey: "barraRed")
        barraDisco = d.bool(forKey: "barraDisco")
        intervalo = d.double(forKey: "intervalo")
    }

    private func guardar(_ v: Bool, _ clave: String) {
        UserDefaults.standard.set(v, forKey: clave)
        alCambiar?()
    }

    func arrancar() {
        _ = medidor.leer()   // la primera lectura solo sirve de punto de partida
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.medir() }
        programar()
    }

    private func programar() {
        temporizador?.invalidate()
        let t = Timer(timeInterval: max(intervalo, 1), repeats: true) { _ in
            MainActor.assumeIsolated { Modelo.compartido.medir() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        temporizador = t
    }

    private func medir() {
        let l = medidor.leer()
        lectura = l
        historial.append(l)
        let limite = l.fecha.addingTimeInterval(-Double(Rango.hora.rawValue) - 5)
        if let primero = historial.firstIndex(where: { $0.fecha >= limite }), primero > 0 {
            historial.removeFirst(primero)
        }
        if panelAbierto, l.fecha.timeIntervalSince(ultimaLecturaProcesos) >= 1.9 {
            leerProcesos()
        }
        alCambiar?()
    }

    private func empezarProcesos() {
        lectorProcesos.reiniciar()
        grupos = lectorProcesos.leer()   // ya ordena por memoria; la CPU llega en un segundo
        ultimaLecturaProcesos = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if self.panelAbierto { self.leerProcesos() }
        }
    }

    private func leerProcesos() {
        grupos = lectorProcesos.leer()
        ultimaLecturaProcesos = Date()
    }

    var masGastan: [Grupo] {
        let ordenados = grupos.sorted {
            orden == .cpu ? ($0.cpu, $0.memoria) > ($1.cpu, $1.memoria) : $0.memoria > $1.memoria
        }
        return Array(ordenados.prefix(7))
    }

    /// Valores de la serie dentro del rango elegido, resumidos en como mucho 120 puntos.
    func serie(_ valor: (Lectura) -> Double) -> [Double] {
        let desde = Date().addingTimeInterval(-Double(rango.rawValue))
        let datos = historial.filter { $0.fecha >= desde }.map(valor)
        let maximo = 120
        guard datos.count > maximo else { return datos }
        let paso = Double(datos.count) / Double(maximo)
        return (0..<maximo).map { i in
            let a = Int(Double(i) * paso), b = max(Int(Double(i + 1) * paso), a + 1)
            let trozo = datos[a..<min(b, datos.count)]
            return trozo.reduce(0, +) / Double(trozo.count)
        }
    }

    func cambiarInicioSesion(_ activar: Bool) {
        do {
            if activar { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            let a = NSAlert()
            a.messageText = "No se pudo cambiar"
            a.informativeText = "Mueve Pulso a la carpeta Aplicaciones y vuelve a intentarlo. (\(error.localizedDescription))"
            a.runModal()
        }
        alIniciarSesion = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - Formatos

func porcentaje(_ x: Double) -> String {
    let v = min(max(x, 0), 9.99)
    return v.formatted(.percent.precision(.fractionLength(v < 0.1 && v > 0 ? 1 : 0)))
}

func bytes(_ b: UInt64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .memory
    return f.string(fromByteCount: Int64(min(b, UInt64(Int64.max))))
}

func espacio(_ b: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    return f.string(fromByteCount: b)
}

func velocidad(_ bps: Double) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    f.allowedUnits = [.useKB, .useMB, .useGB]
    f.allowsNonnumericFormatting = false
    return f.string(fromByteCount: Int64(max(bps, 0))) + "/s"
}

func duracion(_ s: TimeInterval) -> String {
    let f = DateComponentsFormatter()
    f.unitsStyle = .abbreviated
    f.allowedUnits = s >= 86_400 ? [.day, .hour] : [.hour, .minute]
    f.maximumUnitCount = 2
    return f.string(from: s) ?? ""
}
