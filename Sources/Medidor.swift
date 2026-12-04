import Foundation
import Darwin
import IOKit
import IOKit.ps

/// Una foto del estado del Mac en un momento dado.
struct Lectura {
    var fecha = Date()
    // CPU, de 0 a 1
    var cpu: Double = 0
    var cpuUsuario: Double = 0
    var cpuSistema: Double = 0
    var nucleos: [Double] = []
    // Memoria, en bytes
    var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var memUsada: UInt64 = 0
    var memApps: UInt64 = 0
    var memFija: UInt64 = 0
    var memComprimida: UInt64 = 0
    var memCache: UInt64 = 0
    var swap: UInt64 = 0
    var presion: Presion = .normal
    // Red y disco, en bytes por segundo
    var bajada: Double = 0
    var subida: Double = 0
    var lectura: Double = 0
    var escritura: Double = 0
    // Espacio del disco de arranque
    var discoTotal: Int64 = 0
    var discoLibre: Int64 = 0
    var bateria: Bateria?
    /// Uso de la GPU, de 0 a 1 (nil si no se puede leer).
    var gpu: Double?
    var termico: ProcessInfo.ThermalState = .nominal

    var memFraccion: Double { memTotal == 0 ? 0 : Double(memUsada) / Double(memTotal) }
    var discoFraccionUsada: Double { discoTotal == 0 ? 0 : 1 - Double(discoLibre) / Double(discoTotal) }
}

enum Presion: Int {
    case normal = 1, aviso = 2, critica = 4
    var texto: String {
        switch self {
        case .normal: "normal"
        case .aviso: "alta"
        case .critica: "crítica"
        }
    }
}

struct Bateria {
    var porcentaje: Int
    var cargando: Bool
    var enchufado: Bool
    /// Minutos que faltan para vaciarse o llenarse (nil si macOS aún lo está calculando).
    var minutos: Int?
    /// Capacidad que le queda frente a la de fábrica, de 0 a 1 (lo que macOS llama «Capacidad máxima»).
    var salud: Double?
    var ciclos: Int?
}

/// Lee los contadores del sistema y calcula cuánto han cambiado desde la última vez.
final class Medidor {
    private var ticksPrevios: [[UInt32]] = []
    private var redPrevia: (bajada: UInt64, subida: UInt64)?
    private var discoPrevio: (lectura: UInt64, escritura: UInt64)?
    private var fechaPrevia: Date?
    private var espacio: (total: Int64, libre: Int64)?
    private var espacioFecha = Date.distantPast
    private var bateria: Bateria?
    private var bateriaFecha = Date.distantPast
    private var salud: (fraccion: Double?, ciclos: Int?)?
    private var saludFecha = Date.distantPast
    private var nombresRed: [UInt16: Bool] = [:]   // índice de interfaz → ¿es Wi‑Fi o Ethernet?
    private var nombresFecha = Date.distantPast
    private let cola = DispatchQueue(label: "io.github.caraya05.pulso.espacio", qos: .utility)
    private let cerrojo = NSLock()
    private let pagina: UInt64 = {
        var p: vm_size_t = 0
        host_page_size(mach_host_self(), &p)
        return UInt64(p)
    }()

    func leer() -> Lectura {
        var l = Lectura()
        let ahora = l.fecha
        let segundos = fechaPrevia.map { max(ahora.timeIntervalSince($0), 0.001) }
        fechaPrevia = ahora

        leerCPU(&l)
        leerMemoria(&l)

        let red = contadoresRed()
        if let previa = redPrevia, let s = segundos {
            l.bajada = Double(red.bajada &- previa.bajada) / s
            l.subida = Double(red.subida &- previa.subida) / s
        }
        redPrevia = red

        let disco = contadoresDisco()
        if let previo = discoPrevio, let s = segundos {
            l.lectura = Double(disco.lectura &- previo.lectura) / s
            l.escritura = Double(disco.escritura &- previo.escritura) / s
        }
        discoPrevio = disco

        // El espacio libre cambia despacio y calcularlo cuesta: se mira cada minuto, aparte.
        if ahora.timeIntervalSince(espacioFecha) > 60 {
            espacioFecha = ahora
            cola.async { [self] in
                let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [
                    .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                ])
                cerrojo.withLock { espacio = (Int64(v?.volumeTotalCapacity ?? 0), v?.volumeAvailableCapacityForImportantUsage ?? 0) }
            }
        }
        let e = cerrojo.withLock { espacio }
        l.discoTotal = e?.total ?? 0
        l.discoLibre = e?.libre ?? 0

        if ahora.timeIntervalSince(bateriaFecha) > 10 {
            bateriaFecha = ahora
            bateria = leerBateria()
            // La salud cambia muy despacio: basta con mirarla cada 10 minutos.
            if bateria != nil, ahora.timeIntervalSince(saludFecha) > 600 {
                saludFecha = ahora
                salud = leerSalud()
            }
            bateria?.salud = salud?.fraccion
            bateria?.ciclos = salud?.ciclos
        }
        l.bateria = bateria
        l.gpu = leerGPU()
        l.termico = ProcessInfo.processInfo.thermalState
        return l
    }

    // MARK: CPU

    private func leerCPU(_ l: inout Lectura) {
        var n: natural_t = 0
        var info: processor_info_array_t?
        var cuenta: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &n, &info, &cuenta) == KERN_SUCCESS,
              let info else { return }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(cuenta) * MemoryLayout<integer_t>.stride))
        }
        let estados = Int(CPU_STATE_MAX)
        var ticks: [[UInt32]] = []
        for i in 0..<Int(n) {
            ticks.append((0..<estados).map { UInt32(bitPattern: info[i * estados + $0]) })
        }
        defer { ticksPrevios = ticks }
        guard ticksPrevios.count == ticks.count else { return }

        var usuario: UInt64 = 0, sistema: UInt64 = 0, total: UInt64 = 0
        var nucleos: [Double] = []
        for (a, b) in zip(ticks, ticksPrevios) {
            let u = UInt64(a[Int(CPU_STATE_USER)] &- b[Int(CPU_STATE_USER)])
                + UInt64(a[Int(CPU_STATE_NICE)] &- b[Int(CPU_STATE_NICE)])
            let s = UInt64(a[Int(CPU_STATE_SYSTEM)] &- b[Int(CPU_STATE_SYSTEM)])
            let i = UInt64(a[Int(CPU_STATE_IDLE)] &- b[Int(CPU_STATE_IDLE)])
            let t = u + s + i
            nucleos.append(t == 0 ? 0 : Double(u + s) / Double(t))
            usuario += u; sistema += s; total += t
        }
        guard total > 0 else { return }
        l.cpuUsuario = Double(usuario) / Double(total)
        l.cpuSistema = Double(sistema) / Double(total)
        l.cpu = l.cpuUsuario + l.cpuSistema
        l.nucleos = nucleos
    }

    // MARK: Memoria

    private func leerMemoria(_ l: inout Lectura) {
        var e = vm_statistics64()
        var cuenta = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &e) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(cuenta)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &cuenta)
            }
        }
        guard r == KERN_SUCCESS else { return }
        // Las mismas cuentas que el Monitor de Actividad.
        let internas = UInt64(e.internal_page_count)
        let purgables = UInt64(e.purgeable_count)
        l.memApps = (internas > purgables ? internas - purgables : 0) * pagina
        l.memFija = UInt64(e.wire_count) * pagina
        l.memComprimida = UInt64(e.compressor_page_count) * pagina
        l.memUsada = l.memApps + l.memFija + l.memComprimida
        l.memCache = (UInt64(e.external_page_count) + purgables) * pagina

        var swap = xsw_usage()
        var tam = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &tam, nil, 0) == 0 { l.swap = swap.xsu_used }

        var nivel: Int32 = 1
        var t2 = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &nivel, &t2, nil, 0) == 0 {
            l.presion = Presion(rawValue: Int(nivel)) ?? .normal
        }
    }

    // MARK: Red

    /// Bytes recibidos y enviados por Wi‑Fi y Ethernet (interfaces «en»), sin contar dos veces una VPN.
    private func contadoresRed() -> (bajada: UInt64, subida: UInt64) {
        if Date().timeIntervalSince(nombresFecha) > 60 { nombresRed = [:]; nombresFecha = Date() }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var largo = 0
        guard sysctl(&mib, 6, nil, &largo, nil, 0) == 0, largo > 0 else { return (0, 0) }
        var datos = [UInt8](repeating: 0, count: largo)
        guard sysctl(&mib, 6, &datos, &largo, nil, 0) == 0 else { return (0, 0) }
        var bajada: UInt64 = 0, subida: UInt64 = 0
        datos.withUnsafeBytes { p in
            var i = 0
            while i + MemoryLayout<if_msghdr>.size <= largo {
                let h = p.loadUnaligned(fromByteOffset: i, as: if_msghdr.self)
                if Int32(h.ifm_type) == RTM_IFINFO2, i + MemoryLayout<if_msghdr2>.size <= largo {
                    let h2 = p.loadUnaligned(fromByteOffset: i, as: if_msghdr2.self)
                    if esWifiOEthernet(h2.ifm_index) {
                        bajada += h2.ifm_data.ifi_ibytes
                        subida += h2.ifm_data.ifi_obytes
                    }
                }
                guard h.ifm_msglen > 0 else { break }
                i += Int(h.ifm_msglen)
            }
        }
        return (bajada, subida)
    }

    private func esWifiOEthernet(_ indice: UInt16) -> Bool {
        if let v = nombresRed[indice] { return v }
        var nombre = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
        let v = if_indextoname(UInt32(indice), &nombre) != nil && String(cString: nombre).hasPrefix("en")
        nombresRed[indice] = v
        return v
    }

    // MARK: Disco

    private func contadoresDisco() -> (lectura: UInt64, escritura: UInt64) {
        var iterador: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterador)
                == KERN_SUCCESS else { return (0, 0) }
        defer { IOObjectRelease(iterador) }
        var lectura: UInt64 = 0, escritura: UInt64 = 0
        while case let s = IOIteratorNext(iterador), s != 0 {
            if let e = IORegistryEntryCreateCFProperty(s, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any] {
                lectura += (e["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                escritura += (e["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            }
            IOObjectRelease(s)
        }
        return (lectura, escritura)
    }

    // MARK: Batería

    private func leerBateria() -> Bateria? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let lista = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for fuente in lista {
            guard let d = IOPSGetPowerSourceDescription(info, fuente)?.takeUnretainedValue() as? [String: Any],
                  d["Type"] as? String == "InternalBattery" else { continue }
            let actual = d["Current Capacity"] as? Int ?? 0
            let maxima = max(d["Max Capacity"] as? Int ?? 100, 1)
            let cargando = d["Is Charging"] as? Bool ?? false
            let enchufado = d["Power Source State"] as? String == "AC Power"
            let clave = cargando ? "Time to Full Charge" : "Time to Empty"
            let minutos = (d[clave] as? Int).flatMap { $0 > 0 ? $0 : nil }
            return Bateria(porcentaje: actual * 100 / maxima, cargando: cargando, enchufado: enchufado,
                           minutos: enchufado && !cargando ? nil : minutos)
        }
        return nil
    }
}

extension Medidor {
    // MARK: GPU

    /// El mismo dato que el Monitor de Actividad en «Historial de la GPU».
    func leerGPU() -> Double? {
        var iterador: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterador)
                == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterador) }
        var uso: Double?
        while case let s = IOIteratorNext(iterador), s != 0 {
            if let e = IORegistryEntryCreateCFProperty(s, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any],
               let v = (e["Device Utilization %"] as? NSNumber)?.doubleValue {
                uso = max(uso ?? 0, min(v, 100) / 100)
            }
            IOObjectRelease(s)
        }
        return uso
    }

    // MARK: Salud de la batería

    func leerSalud() -> (fraccion: Double?, ciclos: Int?)? {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard s != 0 else { return nil }
        defer { IOObjectRelease(s) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(s, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else { return nil }
        let datos = d["BatteryData"] as? [String: Any] ?? [:]
        func entero(_ k: String) -> Int? { (datos[k] as? NSNumber ?? d[k] as? NSNumber)?.intValue }
        let ciclos = entero("CycleCount")
        let actual = entero("NominalChargeCapacity") ?? entero("AppleRawMaxCapacity")
        var fraccion: Double?
        if let actual, let diseno = entero("DesignCapacity"), diseno > 0, actual > 0 {
            fraccion = min(Double(actual) / Double(diseno), 1)
        }
        return (fraccion, ciclos)
    }
}

/// Cuánto tiempo lleva encendido el Mac.
func tiempoEncendido() -> TimeInterval {
    var arranque = timeval()
    var tam = MemoryLayout<timeval>.size
    guard sysctlbyname("kern.boottime", &arranque, &tam, nil, 0) == 0 else { return ProcessInfo.processInfo.systemUptime }
    return Date().timeIntervalSince1970 - Double(arranque.tv_sec)
}
