//
//  ContentView.swift
//  BeDarked
//
//  Created by wooseob on 9/29/25.
//

import SwiftUI
import Combine

class BluetoothViewModel: ObservableObject {
    @Published var devices: [String] = []
    @Published var isScanning: Bool = false
    
    private var bluetoothManager = BluetoothManager()
    
    func startScan() {
        isScanning = true
        devices = []
        bluetoothManager.scanForDevices { [weak self] foundDevices in
            DispatchQueue.main.async {
                self?.devices = foundDevices
                self?.isScanning = false
            }
        }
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
            List(viewModel.devices, id: \.self) { device in
                Text(device)
            }
        }
        .padding()
    }
}

//#Preview {
//    ContentView()
//}
