import DesignSystem
import Foundation
import VehicleCore

// Names of things. English differs by region, so American readers get "gas" and "tires".

private var isAmerican: Bool { ["US", "CA"].contains(Locale.current.region?.identifier) }

extension DistanceUnit {
  var symbol: String {
    switch self {
    case .kilometers: String(localized: "km", comment: "Short for kilometres")
    case .miles: String(localized: "mi", comment: "Short for miles")
    }
  }

  var name: String {
    switch self {
    case .kilometers: String(localized: "Kilometres")
    case .miles: String(localized: "Miles")
    }
  }
}

extension QuantityUnit {
  var symbol: String {
    switch self {
    case .liters: String(localized: "L", comment: "Short for litres")
    case .usGallons, .ukGallons: String(localized: "gal", comment: "Short for gallons")
    case .kilograms: String(localized: "kg", comment: "Short for kilograms")
    case .kilowattHours: String(localized: "kWh", comment: "Short for kilowatt-hours")
    }
  }

  var name: String {
    switch self {
    case .liters: String(localized: "Litres")
    case .usGallons: String(localized: "US gallons")
    case .ukGallons: String(localized: "UK gallons")
    case .kilograms: String(localized: "Kilograms")
    case .kilowattHours: String(localized: "Kilowatt-hours")
    }
  }

  /// One of them, as in "further per litre".
  var one: String {
    switch self {
    case .liters: String(localized: "litre")
    case .usGallons, .ukGallons: String(localized: "gallon")
    case .kilograms: String(localized: "kilogram")
    case .kilowattHours: String(localized: "kWh", comment: "Short for kilowatt-hours")
    }
  }

  /// "Price per litre"
  var priceLabel: String {
    switch self {
    case .liters: String(localized: "Price per litre")
    case .usGallons, .ukGallons: String(localized: "Price per gallon")
    case .kilograms: String(localized: "Price per kilogram")
    case .kilowattHours: String(localized: "Price per kWh")
    }
  }
}

extension EconomyUnit {
  var symbol: String {
    switch self {
    case .kmPerLiter: String(localized: "km/L", comment: "Kilometres per litre")
    case .litersPer100Km: String(localized: "L/100 km", comment: "Litres per 100 kilometres")
    case .mpgUS, .mpgUK: String(localized: "mpg", comment: "Miles per gallon")
    case .kmPerKg: String(localized: "km/kg", comment: "Kilometres per kilogram")
    case .kgPer100Km: String(localized: "kg/100 km", comment: "Kilograms per 100 kilometres")
    case .milesPerKg: String(localized: "mi/kg", comment: "Miles per kilogram")
    case .kmPerKWh: String(localized: "km/kWh", comment: "Kilometres per kilowatt-hour")
    case .milesPerKWh: String(localized: "mi/kWh", comment: "Miles per kilowatt-hour")
    case .whPerKm: String(localized: "Wh/km", comment: "Watt-hours per kilometre")
    case .kWhPer100Km: String(localized: "kWh/100 km", comment: "Kilowatt-hours per 100 kilometres")
    }
  }

  /// Tells the two gallons apart where someone chooses a unit.
  var name: String {
    switch self {
    case .mpgUS: String(localized: "mpg (US)")
    case .mpgUK: String(localized: "mpg (UK)")
    default: symbol
    }
  }
}

extension BodyType {
  var name: String {
    switch self {
    case .hatchback: String(localized: "Hatchback")
    case .sedan: String(localized: "Sedan")
    case .suv: String(localized: "SUV")
    case .pickup: String(localized: "Pickup")
    case .van: String(localized: "Van")
    case .motorcycle: String(localized: "Motorcycle")
    case .scooter: String(localized: "Scooter")
    }
  }
}

extension EnergySource {
  var name: String {
    switch self {
    case .petrol: isAmerican ? String(localized: "Gas", comment: "Petrol, for American readers") : String(localized: "Petrol")
    case .diesel: String(localized: "Diesel")
    case .cng: String(localized: "CNG", comment: "Compressed natural gas")
    case .lpg: String(localized: "LPG", comment: "Liquefied petroleum gas")
    case .electric: String(localized: "Electric")
    }
  }

  var symbol: String {
    switch self {
    case .petrol, .diesel: "fuelpump.fill"
    case .cng, .lpg: "flame.fill"
    case .electric: "bolt.fill"
    }
  }

  var tank: TankView.Kind {
    switch self {
    case .petrol, .diesel: .tank
    case .cng, .lpg: .cylinder
    case .electric: .battery
    }
  }
}

extension Paint {
  var name: String {
    switch self {
    case .white: String(localized: "White")
    case .silver: String(localized: "Silver")
    case .gray: String(localized: "Grey")
    case .black: String(localized: "Black")
    case .red: String(localized: "Red")
    case .maroon: String(localized: "Maroon")
    case .orange: String(localized: "Orange")
    case .yellow: String(localized: "Yellow")
    case .green: String(localized: "Green")
    case .teal: String(localized: "Teal")
    case .blue: String(localized: "Blue")
    case .navy: String(localized: "Navy")
    case .brown: String(localized: "Brown")
    case .beige: String(localized: "Beige")
    }
  }
}

extension ServiceItem {
  var name: String {
    switch self {
    case .oil: String(localized: "Oil change")
    case .tyres: isAmerican ? String(localized: "Tires", comment: "Tyres, for American readers") : String(localized: "Tyres")
    case .brakes: String(localized: "Brakes")
    case .chain: String(localized: "Chain")
    case .custom: String(localized: "Other work")
    }
  }

  var symbol: String {
    switch self {
    case .oil: "drop.fill"
    case .tyres: "circle.circle.fill"
    case .brakes: "exclamationmark.brakesignal"
    case .chain: "link"
    case .custom: "wrench.adjustable.fill"
    }
  }
}

extension ServicePlan {
  var name: String { item == .custom && !customName.isEmpty ? customName : item.name }
}

extension ServiceRecordItem {
  var name: String { item == .custom && !customName.isEmpty ? customName : item.name }
}

extension DocumentType {
  /// What people call it where they live.
  var name: String {
    let region = Locale.current.region?.identifier
    return switch self {
    case .insurance: String(localized: "Insurance")
    case .registration: String(localized: "Registration")
    case .licence:
      isAmerican ? String(localized: "Driver’s license", comment: "For American readers") : String(localized: "Driving licence")
    case .roadTax: region == "US" ? String(localized: "Registration fee", comment: "Yearly road tax in the US") : String(localized: "Road tax")
    case .inspection:
      switch region {
      case "IN": String(localized: "PUC certificate", comment: "Pollution Under Control, the emission test in India")
      case "GB": String(localized: "MOT", comment: "The yearly vehicle test in the UK")
      case "US": String(localized: "Smog check", comment: "The emission test in the US")
      default: String(localized: "Inspection")
      }
    case .other: String(localized: "Other document")
    }
  }

  var symbol: String {
    switch self {
    case .insurance: "shield.lefthalf.filled"
    case .registration: "doc.text.fill"
    case .licence: "person.text.rectangle.fill"
    case .roadTax: "building.columns.fill"
    case .inspection: "checkmark.seal.fill"
    case .other: "doc.fill"
    }
  }
}

extension VehicleDocument {
  var name: String { title.isEmpty ? type.name : title }
}

extension PaymentFrequency {
  var name: String {
    switch self {
    case .weekly: String(localized: "Every week")
    case .monthly: String(localized: "Every month")
    case .quarterly: String(localized: "Every 3 months")
    case .halfYearly: String(localized: "Every 6 months")
    case .yearly: String(localized: "Every year")
    }
  }
}

extension StatsPeriod {
  var name: String {
    switch self {
    case .month: String(localized: "Month", comment: "Period in Stats")
    case .quarter: String(localized: "3 months", comment: "Period in Stats")
    case .year: String(localized: "Year", comment: "Period in Stats")
    case .all: String(localized: "All", comment: "Period in Stats: all time")
    }
  }
}
