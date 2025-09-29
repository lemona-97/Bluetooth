//
//  ContentView.swift
//  BeDarked
//
//  Created by wooseob on 9/29/25.
//

import SwiftUI
import Combine
import CoreBluetooth

class BluetoothViewModel: ObservableObject {
    @Published var devices: [String] = []
    @Published var peripherals: [CBPeripheral] = []
    @Published var isScanning: Bool = false
    
    private var bluetoothManager = BluetoothManager()
    
    func startScan() {
        isScanning = true
        devices = []
        peripherals = []
        bluetoothManager.scanForDevices { [weak self] foundDevices, foundPeripherals in
            DispatchQueue.main.async {
                self?.devices = foundDevices
                self?.peripherals = foundPeripherals
                self?.isScanning = false
            }
        }
    }
    
    func connect(to peripheral: CBPeripheral) {
        bluetoothManager.connectPeripheral(peripheral)
    }
}

struct ContentView: View {
    @StateObject private var viewModel = BluetoothViewModel()
    
    var body: some View {
        VStack {
            Button("조회하기") {
                viewModel.startScan()
            }
            if viewModel.isScanning {
                ProgressView()
            }
            List(Array(zip(viewModel.devices.indices, viewModel.devices)), id: \.1) { index, device in
                HStack {
                    Text(device)
                    Spacer()
                    if viewModel.peripherals.indices.contains(index) {
                        let peripheral = viewModel.peripherals[index]
                        if peripheral.state == .connected {
                            Text("연결됨")
                                .foregroundColor(.green)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if viewModel.peripherals.indices.contains(index) {
                        let peripheral = viewModel.peripherals[index]
                        viewModel.connect(to: peripheral)
                    }
                }
            }
        }
        .padding()
    }
}

//#Preview {
//    ContentView()
//}
