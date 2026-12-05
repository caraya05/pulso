import AppKit
import ServiceManagement
import SwiftUI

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

enum TamanoWidget: String, CaseIterable, Identifiable {
    case compacto = "Compacto", mediano = "Mediano", completo = "Completo"
    var id: String { rawValue }
}

/// El estado de la app: la última lectura, la última hora de historial y lo que más gasta.
@MainActor
final class Modelo: ObservableObject {
    static let compartido = Modelo()

    // Sin @Published: el panel solo se entera de los cambios mientras está abierto (ver «avisar»),
    // así, cerrado, SwiftUI no redibuja nada.
    private(set) var lectura = Lectura()
    private(set) var historial: [Lectura] = []
    private(set) var grupos: [Grupo] = []
    /// Cuántas lecturas van desde que se abrió Pulso: los gráficos lo usan para deslizarse.
    private(set) var muestras = 0
    @Published var rango: Rango = .minuto
    @Published var orden: Orden = .cpu
    @Published var viendoAjustes = false

    // Ajustes (se guardan solos)
    @Published var barraCPU: Bool { didSet { guardar(barraCPU, "barraCPU") } }
    @Published var barraMemoria: Bool { didSet { guardar(barraMemoria, "barraMemoria") } }
    @Published var barraRed: Bool { didSet { guardar(barraRed, "barraRed") } }
    @Published var barraDisco: Bool { didSet { guardar(barraDisco, "barraDisco") } }
    @Published var barraGPU: Bool { didSet { guardar(barraGPU, "barraGPU") } }
    @Published var avisoCPU: Bool { didSet { guardarAviso(avisoCPU, "avisoCPU") } }
    @Published var avisoMemoria: Bool { didSet { guardarAviso(avisoMemoria, "avisoMemoria") } }
    @Published var avisoDisco: Bool { didSet { guardarAviso(avisoDisco, "avisoDisco") } }
    @Published var avisoBateria: Bool { didSet { guardarAviso(avisoBateria, "avisoBateria") } }
    @Published var intervalo: Double {
        didSet { UserDefaults.standard.set(intervalo, forKey: "intervalo"); programar() }
    }
    @Published var widgetActivo: Bool {
        didSet { UserDefaults.standard.set(widgetActivo, forKey: "widgetActivo"); alCambiarWidget?() }
    }
    @Published var widgetTamano: TamanoWidget {
        didSet {
            UserDefaults.standard.set(widgetTamano.rawValue, forKey: "widgetTamano")
            if necesitaProcesos && grupos.isEmpty { empezarProcesos() }
            alCambiarWidget?()
        }
    }
    @Published var widgetFijo: Bool {
        didSet { UserDefaults.standard.set(widgetFijo, forKey: "widgetFijo"); alCambiarWidget?() }
    }
    @Published var alIniciarSesion: Bool = SMAppService.mainApp.status == .enabled

    /// Se llama en cada lectura, para repintar la barra de menús.
    var alCambiar: (() -> Void)?
    /// Se llama cuando cambian las opciones del widget de escritorio.
    var alCambiarWidget: (() -> Void)?

    /// El panel está a la vista: solo entonces se miran los procesos, para gastar lo mínimo.
    var panelAbierto = false {
        didSet {
            guard panelAbierto != oldValue else { return }
            if panelAbierto { objectWillChange.send(); empezarProcesos() }
        }
    }

    /// El widget de escritorio está visible (sin tapar por otras ventanas ni con pantalla apagada).
    var widgetVisible = false {
        didSet {
            guard widgetVisible != oldValue else { return }
            if widgetVisible {
                objectWillChange.send()
                if widgetTamano == .completo { empezarProcesos() }
            }
        }
    }

    var hayVistaVisible: Bool { panelAbierto || widgetVisible }
    var necesitaProcesos: Bool { panelAbierto || (widgetVisible && widgetTamano == .completo) }

    private let medidor = Medidor()
    private let lectorProcesos = LectorProcesos()
    private var temporizador: Timer?
    private var ultimaLecturaProcesos = Date.distantPast

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["barraCPU": true, "barraMemoria": true, "barraRed": false, "barraDisco": false,
                              "barraGPU": false, "intervalo": 2.0, "avisoCPU": true, "avisoMemoria": true,
                              "avisoDisco": true, "avisoBateria": true,
                              "widgetActivo": false, "widgetTamano": TamanoWidget.mediano.rawValue, "widgetFijo": false])
        barraCPU = d.bool(forKey: "barraCPU")
        barraMemoria = d.bool(forKey: "barraMemoria")
        barraRed = d.bool(forKey: "barraRed")
        barraDisco = d.bool(forKey: "barraDisco")
        barraGPU = d.bool(forKey: "barraGPU")
        avisoCPU = d.bool(forKey: "avisoCPU")
        avisoMemoria = d.bool(forKey: "avisoMemoria")
        avisoDisco = d.bool(forKey: "avisoDisco")
        avisoBateria = d.bool(forKey: "avisoBateria")
        intervalo = d.double(forKey: "intervalo")
        widgetActivo = d.bool(forKey: "widgetActivo")
        widgetTamano = TamanoWidget(rawValue: d.string(forKey: "widgetTamano") ?? "") ?? .mediano
        widgetFijo = d.bool(forKey: "widgetFijo")
    }

    private func guardarAviso(_ v: Bool, _ clave: String) {
        UserDefaults.standard.set(v, forKey: clave)
        if v { Avisos.compartido.pedirPermisoSiHaceFalta() }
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
        avisar {
            muestras += 1
            lectura = l
            historial.append(l)
            let limite = l.fecha.addingTimeInterval(-Double(Rango.hora.rawValue) - 5)
            if let primero = historial.firstIndex(where: { $0.fecha >= limite }), primero > 0 {
                historial.removeFirst(primero)
            }
        }
        Avisos.compartido.revisar(l)
        if necesitaProcesos, l.fecha.timeIntervalSince(ultimaLecturaProcesos) >= 1.9 {
            leerProcesos()
        }
        alCambiar?()
    }

    private func empezarProcesos() {
        lectorProcesos.reiniciar()
        animando(.snappy) { grupos = lectorProcesos.leer() }   // ya ordena por memoria; la CPU llega en un segundo
        ultimaLecturaProcesos = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if self.necesitaProcesos { self.leerProcesos() }
        }
    }

    private func leerProcesos() {
        let nuevos = lectorProcesos.leer()
        // Solo se anima si cambia el orden de la lista; si no, los números cambian sin más.
        if nuevos.map(\.id) == grupos.map(\.id) || masGastanIDs(nuevos) == masGastanIDs(grupos) {
            avisar { grupos = nuevos }
        } else {
            animando(.snappy(duration: 0.45)) { grupos = nuevos }
        }
        ultimaLecturaProcesos = Date()
    }

    /// Avisa a la vista (panel o widget) si está visible sin animar nada: cada gráfico y barra anima lo suyo.
    private func avisar(_ cambio: () -> Void) {
        if hayVistaVisible { objectWillChange.send() }
        cambio()
    }

    private func masGastanIDs(_ g: [Grupo]) -> [String] {
        g.sorted { orden == .cpu ? ($0.cpu, $0.memoria) > ($1.cpu, $1.memoria) : $0.memoria > $1.memoria }
            .prefix(7).map(\.id)
    }

    /// Los cambios se animan solo con una vista visible y si no has pedido «Reducir movimiento».
    private func animando(_ a: Animation, _ cambio: () -> Void) {
        guard hayVistaVisible else { return cambio() }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            objectWillChange.send()
            cambio()
        } else {
            withAnimation(a) {
                objectWillChange.send()
                cambio()
            }
        }
    }

    /// Cuántos puntos caben en un gráfico: así el gráfico avanza de derecha a izquierda.
    var capacidad: Int {
        let puntos = Int(Double(rango.rawValue) / max(intervalo, 1)) + 1
        return rango == .minuto ? puntos : min(puntos, 120)
    }

    var masGastan: [Grupo] {
        let ordenados = grupos.sorted {
            orden == .cpu ? ($0.cpu, $0.memoria) > ($1.cpu, $1.memoria) : $0.memoria > $1.memoria
        }
        return Array(ordenados.prefix(7))
    }

    /// Posición del punto más reciente. Al llegar uno nuevo, este número sube en uno y el gráfico
    /// se desliza un paso. Con 10 min o 1 hora llenos, los puntos son promedios que se recalculan
    /// enteros, así que ahí no se desliza (0).
    var fin: Double {
        let desde = Date().addingTimeInterval(-Double(rango.rawValue))
        let n = historial.count - (historial.firstIndex { $0.fecha >= desde } ?? historial.count)
        return n > 120 ? 0 : Double(muestras)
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
