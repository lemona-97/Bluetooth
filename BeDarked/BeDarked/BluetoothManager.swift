//
//  BluetoothManager.swift
//  BeDarked
//
//  Created by wooseob on 9/29/25.
//

import CoreBluetooth
import Combine

/// 블루투스 주변기기 관리 클래스
final class BluetoothManager: NSObject {
   private var cancellables = Set<AnyCancellable>()
   /// 중앙 관리자 인스턴스
   private var centralManager: CBCentralManager!
   /// 발견된 주변기기 목록
   private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
   /// 연결된 주변기기 목록
   private var connectedPeripherals: [UUID: CBPeripheral] = [:] {
      didSet {
         print("연결된 기기 목록: \(connectedPeripherals)")
      }
   }
   /// 스캔 요청 여부
   private var shouldScan: Bool = false
   /// 발견된 기기 목록 업데이트 콜백
   private var devicesUpdateHandler: (([String], [CBPeripheral]) -> Void)?
   /// RSSI 저장 딕셔너리
   private var rssiDict: [UUID: NSNumber] = [:]

   /// 초기화 메서드
   override init() {
      super.init()
      centralManager = CBCentralManager(delegate: self, queue: .main)
   }

   /// 주변 기기 스캔 시작 및 발견 목록을 콜백으로 전달
   /// - Parameter update: 발견된 기기 이름 목록과 주변기기 목록을 계속 전달하는 콜백
   func scanForDevices(update: @escaping ([String], [CBPeripheral]) -> Void) {
      devicesUpdateHandler = update
      discoveredPeripherals.removeAll()
      rssiDict.removeAll()
      shouldScan = true

      if centralManager.state == .poweredOn {
         centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
         )
      }
      // poweredOn이 아니면 centralManagerDidUpdateState에서 켜졌을 때 스캔 시작
      Just(())
         .delay(for: .seconds(5), scheduler: RunLoop.main)
         .sink { [weak self] _ in
            self?.stopScan()
         }.store(in: &cancellables)
   }

   /// 스캔 중지
   func stopScan() {
      shouldScan = false
      centralManager.stopScan()
   }

   /// 연결 시도 (페어링이 필요한 경우 시스템이 처리)
   func connectPeripheral(_ peripheral: CBPeripheral) {
      centralManager.connect(peripheral, options: nil)
   }

   /// 발견된 목록을 문자열 배열로 변환하여 콜백 호출
   private func notifyDiscoveredNames() {
      let sortedPeripherals = discoveredPeripherals.values.sorted(by: { lhs, rhs in
         let lhsRSSI = rssiDict[lhs.identifier] ?? NSNumber(value: Int.min)
         let rhsRSSI = rssiDict[rhs.identifier] ?? NSNumber(value: Int.min)
         return lhsRSSI.intValue > rhsRSSI.intValue
      })
      let names = sortedPeripherals.map { peripheral in
         let rssiValue = rssiDict[peripheral.identifier]?.intValue ?? 0
         let deviceName: String
         if let name = peripheral.name, !name.isEmpty {
            deviceName = name
         } else {
            // 이름이 없는 경우 식별자 일부를 표시
            deviceName = "Unknown (\(peripheral.identifier.uuidString.prefix(6)))"
         }
         return "\(deviceName) (RSSI: \(rssiValue))"
      }
      devicesUpdateHandler?(names, sortedPeripherals)
   }
}

extension BluetoothManager: CBCentralManagerDelegate {
   /// 블루투스 상태가 변경되었을 때 호출되는 메서드
   ///
   /// - Parameter central: 상태가 변경된 중앙 관리자 인스턴스
   func centralManagerDidUpdateState(_ central: CBCentralManager) {
      /// 블루투스가 켜져있으면 요청된 경우 주변 기기 스캔 시작
      if central.state == .poweredOn {
         if shouldScan {
            central.scanForPeripherals(
               withServices: nil,
               options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
            )
         }
      } else {
         // 전원이 꺼지는 경우 스캔 중지
         central.stopScan()
      }
   }
   
   /// 주변기기를 발견했을 때 호출되는 메서드
   ///
   /// - Parameters:
   ///   - central: 중앙 관리자 인스턴스
   ///   - peripheral: 발견된 주변기기
   ///   - advertisementData: 광고 데이터
   ///   - RSSI: 신호 세기
   func centralManager(_ central: CBCentralManager,
                       didDiscover peripheral: CBPeripheral,
                       advertisementData: [String: Any],
                       rssi RSSI: NSNumber) {
      discoveredPeripherals[peripheral.identifier] = peripheral
      rssiDict[peripheral.identifier] = RSSI
      // 단순 조회 UI에서는 자동 연결하지 않음
      notifyDiscoveredNames()
   }
   
   /// 주변기기와 연결에 성공했을 때 호출되는 메서드
   ///
   /// - Parameters:
   ///   - central: 중앙 관리자 인스턴스
   ///   - peripheral: 연결된 주변기기
   func centralManager(_ central: CBCentralManager,
                       didConnect peripheral: CBPeripheral) {
      connectedPeripherals[peripheral.identifier] = peripheral
      peripheral.delegate = self
      peripheral.discoverServices(nil)
   }
}

extension BluetoothManager: CBPeripheralDelegate {
   /// 주변기기의 서비스를 발견했을 때 호출되는 메서드
   ///
   /// - Parameters:
   ///   - peripheral: 서비스가 발견된 주변기기
   ///   - error: 서비스 발견 중 발생한 에러 (없으면 nil)
   func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
      guard let services = peripheral.services else { return }
      for service in services {
         peripheral.discoverCharacteristics(nil, for: service)
      }
   }
   
   /// 주변기기의 서비스에 대한 특성(Characteristic)을 발견했을 때 호출되는 메서드
   ///
   /// - Parameters:
   ///   - peripheral: 특성이 발견된 주변기기
   ///   - service: 특성이 발견된 서비스
   ///   - error: 특성 발견 중 발생한 에러 (없으면 nil)
   func peripheral(_ peripheral: CBPeripheral,
                   didDiscoverCharacteristicsFor service: CBService,
                   error: Error?) {
      guard let characteristics = service.characteristics else { return }
      for char in characteristics {
         /// 특성이 알림(notify)을 지원하면 구독 시작
         if char.properties.contains(.notify) {
            peripheral.setNotifyValue(true, for: char)
         }
         /// 특성이 쓰기를 지원하면 추후 쓰기 작업을 위해 저장 가능
      }
   }
   
   /// 주변기기의 특성 값이 변경되었을 때 호출되는 메서드 (Notify 포함)
   ///
   /// - Parameters:
   ///   - peripheral: 값이 변경된 주변기기
   ///   - characteristic: 값이 변경된 특성
   ///   - error: 값 업데이트 중 발생한 에러 (없으면 nil)
   func peripheral(_ peripheral: CBPeripheral,
                   didUpdateValueFor characteristic: CBCharacteristic,
                   error: Error?) {
      guard let data = characteristic.value else { return }
      
      /// 데이터를 보낸 기기 식별
      let deviceID = peripheral.identifier
      print("기기: \(deviceID), characteristic: \(characteristic.uuid), 데이터: \(data)")
      
      /// 기기별 데이터 처리 로직 구현
   }
}
