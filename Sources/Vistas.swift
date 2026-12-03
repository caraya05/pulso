import SwiftUI
import AppKit

/// El panel que se abre desde la barra de menús.
struct Panel: View {
    @ObservedObject var m: Modelo
    var cerrar: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cabecera
            if m.viendoAjustes {
                Ajustes(m: m)
            } else {
                contenido
            }
        }
        .padding(14)
        .frame(width: 392)
    }

    private var cabecera: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform.path.ecg")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 0) {
                Text("Pulso").font(.headline)
                Text("Encendido hace \(duracion(tiempoEncendido()))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                withAnimation(.snappy) { m.viendoAjustes.toggle() }
            } label: {
                Image(systemName: m.viendoAjustes ? "xmark" : "gearshape")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help(m.viendoAjustes ? "Volver" : "Ajustes")
        }
    }

    private var contenido: some View {
        let l = m.lectura
        return VStack(alignment: .leading, spacing: 12) {
            if !UserDefaults.standard.bool(forKey: "bienvenida") {
                Bienvenida()
            }

            Picker("Gráficos", selection: $m.rango) {
                ForEach(Rango.allCases) { Text($0.texto).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Tarjeta(titulo: "CPU", simbolo: "cpu", valor: porcentaje(l.cpu), color: .green,
                            series: [m.serie { $0.cpu }], maximo: 1) {
                        Nucleos(valores: l.nucleos)
                        Text("Apps \(porcentaje(l.cpuUsuario)) · Sistema \(porcentaje(l.cpuSistema))")
                    }
                    Tarjeta(titulo: "Memoria", simbolo: "memorychip", valor: porcentaje(l.memFraccion),
                            color: colorPresion(l.presion), series: [m.serie { $0.memFraccion }], maximo: 1) {
                        Text("\(bytes(l.memUsada)) de \(bytes(l.memTotal))")
                        Text("Presión \(l.presion.texto)" + (l.swap > 0 ? " · swap \(bytes(l.swap))" : ""))
                    }
                }
                GridRow {
                    Tarjeta(titulo: "Red", simbolo: "network", valor: "↓ " + velocidad(l.bajada), color: .blue,
                            series: [m.serie { $0.bajada }, m.serie { $0.subida }], maximo: nil,
                            colorSegundo: .orange) {
                        Text("↑ \(velocidad(l.subida))").foregroundStyle(.orange)
                        Text("Wi‑Fi y Ethernet")
                    }
                    Tarjeta(titulo: "Disco", simbolo: "internaldrive", valor: espacio(l.discoLibre) + " libres",
                            color: .purple, series: [m.serie { $0.lectura }, m.serie { $0.escritura }], maximo: nil,
                            colorSegundo: .pink) {
                        Barra(fraccion: l.discoFraccionUsada, color: .purple)
                        Text("Lee \(velocidad(l.lectura)) · escribe \(velocidad(l.escritura))")
                    }
                }
            }

            HStack(spacing: 8) {
                if let b = l.bateria { Chip(simbolo: simboloBateria(b), color: b.porcentaje <= 20 && !b.enchufado ? .red : .green, texto: textoBateria(b)) }
                Chip(simbolo: "thermometer.medium", color: colorTermico(l.termico), texto: "Temperatura: \(textoTermico(l.termico))")
                    .help("macOS no deja leer los grados sin permisos especiales. Este es su propio aviso: si sube, el Mac va más lento para enfriarse.")
            }

            Divider()

            HStack {
                Text("Lo que más gasta").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Ordenar por", selection: $m.orden) {
                    ForEach(Orden.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }

            VStack(spacing: 2) {
                let filas = m.masGastan
                let tope = max(filas.map { m.orden == .cpu ? $0.cpu : Double($0.memoria) }.max() ?? 1, 0.0001)
                ForEach(filas) { g in
                    Fila(g: g, orden: m.orden, tope: tope)
                }
                if filas.isEmpty {
                    Text("Midiendo…").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
            Text("Pasa el ratón por una app para cerrarla, o haz clic derecho para forzar el cierre. Los procesos del sistema están en el Monitor de Actividad.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack {
                Button("Monitor de Actividad") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                    cerrar()
                }
                Spacer()
                Button("Salir de Pulso") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.callout)
        }
    }
}

struct Bienvenida: View {
    @StateObject private var visible = Caja(true)
    var body: some View {
        if visible.valor {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "menubar.arrow.up.rectangle").font(.title2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pulso vive en la barra de menús").font(.callout.weight(.semibold))
                    Text("Arriba ves la CPU y la memoria. Haz clic ahí cuando el Mac vaya lento para ver qué app lo está frenando. Elige qué mostrar en ⚙︎.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    UserDefaults.standard.set(true, forKey: "bienvenida")
                    withAnimation { visible.valor = false }
                } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .buttonStyle(.borderless)
                .help("Entendido")
            }
            .padding(10)
            .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

// MARK: - Tarjetas

struct Tarjeta<Detalle: View>: View {
    let titulo: String
    let simbolo: String
    let valor: String
    let color: Color
    let series: [[Double]]
    let maximo: Double?
    var colorSegundo: Color = .orange
    @ViewBuilder var detalle: () -> Detalle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: simbolo).foregroundStyle(color)
                Text(titulo).foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            Text(valor)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            let tope = maximo ?? max(series.flatMap { $0 }.max() ?? 1, 1)
            ZStack {
                if series.count > 1 { Grafica(valores: series[1], maximo: tope, color: colorSegundo, relleno: false) }
                Grafica(valores: series[0], maximo: tope, color: color, relleno: true)
            }
            .frame(height: 40)
            VStack(alignment: .leading, spacing: 3) { detalle() }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Un gráfico de área sencillo; el valor más reciente queda a la derecha.
struct Grafica: View {
    let valores: [Double]
    let maximo: Double
    let color: Color
    var relleno = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let n = max(valores.count - 1, 1)
            let puntos: [CGPoint] = valores.enumerated().map { i, v in
                CGPoint(x: w * CGFloat(i) / CGFloat(n), y: h - h * CGFloat(min(max(v / maximo, 0), 1)))
            }
            if puntos.count > 1 {
                if relleno {
                    Path { p in
                        p.move(to: CGPoint(x: puntos[0].x, y: h))
                        puntos.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: puntos.last!.x, y: h))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                }
                Path { p in p.addLines(puntos) }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            } else {
                Rectangle().fill(color.opacity(0.08))
            }
        }
    }
}

struct Nucleos: View {
    let valores: [Double]
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(valores.enumerated()), id: \.offset) { _, v in
                ZStack(alignment: .bottom) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(.green.opacity(0.8)).frame(height: max(2, 12 * v))
                }
                .frame(height: 12)
            }
        }
        .help("Cada barra es un núcleo del procesador")
    }
}

struct Barra: View {
    let fraccion: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color.opacity(0.8)).frame(width: g.size.width * min(max(fraccion, 0), 1))
            }
        }
        .frame(height: 5)
        .help("Espacio usado del disco: \(porcentaje(fraccion))")
    }
}

struct Chip: View {
    let simbolo: String
    let color: Color
    let texto: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: simbolo).foregroundStyle(color)
            Text(texto).foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }
}

// MARK: - Lo que más gasta

struct Fila: View {
    let g: Grupo
    let orden: Orden
    let tope: Double
    @StateObject private var encima = Caja(false)

    var body: some View {
        let valor = orden == .cpu ? g.cpu : Double(g.memoria)
        HStack(spacing: 8) {
            Image(nsImage: g.icono)
                .resizable()
                .interpolation(.high)
                .frame(width: 20, height: 20)
                .foregroundStyle(.secondary)
            Text(g.nombre).lineLimit(1).truncationMode(.middle)
            if g.pids.count > 1 {
                Text("\(g.pids.count)").font(.caption2).foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
                    .help("\(g.pids.count) procesos")
            }
            Spacer(minLength: 4)
            if encima.valor && !Cierre.esPulso(g) {
                Button {
                    Cierre.cerrar(g)
                } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(g.esApp ? "Cerrar \(g.nombre)" : "Terminar \(g.nombre)")
            }
            Text(orden == .cpu ? porcentaje(g.cpu) : bytes(g.memoria))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 70, alignment: .trailing)
        }
        .font(.callout)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(alignment: .leading) {
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill((orden == .cpu ? Color.green : Color.blue).opacity(0.12))
                    .frame(width: geo.size.width * min(max(valor / tope, 0), 1))
            }
        }
        .background(encima.valor ? Color.primary.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
        .onHover { encima.valor = $0 }
        .contextMenu {
            if !Cierre.esPulso(g) {
                Button(g.esApp ? "Cerrar" : "Terminar") { Cierre.cerrar(g) }
                Button("Forzar cierre…") { Cierre.forzar(g) }
                Divider()
            }
            Button("Mostrar en el Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: g.id)])
            }
        }
    }
}

// MARK: - Ajustes

struct Ajustes: View {
    @ObservedObject var m: Modelo

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("En la barra de menús").font(.subheadline.weight(.semibold))
                Toggle("CPU", isOn: $m.barraCPU)
                Toggle("Memoria", isOn: $m.barraMemoria)
                Toggle("Red (bajada y subida)", isOn: $m.barraRed)
                Toggle("Espacio libre del disco", isOn: $m.barraDisco)
                Text("Si lo desactivas todo, verás solo el icono de Pulso.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Actualizar cada").font(.subheadline.weight(.semibold))
                Picker("Actualizar cada", selection: $m.intervalo) {
                    Text("1 segundo").tag(1.0)
                    Text("2 segundos").tag(2.0)
                    Text("5 segundos").tag(5.0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("Cuanto menos a menudo, menos batería gasta (aunque Pulso ya gasta muy poco).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Abrir Pulso al iniciar sesión", isOn: Binding(
                get: { m.alIniciarSesion },
                set: { m.cambiarInicioSesion($0) }
            ))
            HStack {
                Text("Versión \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Listo") { withAnimation(.snappy) { m.viendoAjustes = false } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

// MARK: - Textos y colores

func colorPresion(_ p: Presion) -> Color {
    switch p {
    case .normal: .blue
    case .aviso: .yellow
    case .critica: .red
    }
}

func textoTermico(_ t: ProcessInfo.ThermalState) -> String {
    switch t {
    case .nominal: "normal"
    case .fair: "templado"
    case .serious: "caliente"
    case .critical: "muy caliente"
    @unknown default: "normal"
    }
}

func colorTermico(_ t: ProcessInfo.ThermalState) -> Color {
    switch t {
    case .nominal: .green
    case .fair: .yellow
    case .serious: .orange
    case .critical: .red
    @unknown default: .green
    }
}

func simboloBateria(_ b: Bateria) -> String {
    if b.cargando { return "battery.100percent.bolt" }
    switch b.porcentaje {
    case ..<13: return "battery.0percent"
    case ..<38: return "battery.25percent"
    case ..<63: return "battery.50percent"
    case ..<88: return "battery.75percent"
    default: return "battery.100percent"
    }
}

func textoBateria(_ b: Bateria) -> String {
    var t = "\(b.porcentaje) %"
    if b.cargando {
        t += " · cargando"
        if let m = b.minutos { t += ", llena en \(duracion(Double(m) * 60))" }
    } else if b.enchufado {
        t += " · enchufado"
    } else if let m = b.minutos {
        t += " · quedan \(duracion(Double(m) * 60))"
    }
    return t
}

/// Sustituto de @State (las herramientas de línea de comandos no traen la macro de SwiftUI).
final class Caja<T>: ObservableObject {
    @Published var valor: T
    init(_ v: T) { valor = v }
}
