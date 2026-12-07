import Foundation
import ServiceManagement

enum LoginItemError: LocalizedError {
    case needsApproval

    var errorDescription: String? {
        "系统要求先在“登录项”里允许 Will Do It。默认是关闭的。"
    }
}

enum LoginItem {
    static func set(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        if enabled {
            if service.status != .enabled {
                try service.register()
            }
            if service.status == .requiresApproval {
                throw LoginItemError.needsApproval
            }
        } else if service.status == .enabled {
            try service.unregister()
        }
    }
}
