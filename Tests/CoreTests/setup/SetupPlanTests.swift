import Testing
@testable import DeskCore

struct SetupPlanTests {
    @Test(arguments: [
        ("/Applications/Better Mac.app", InstallPlace.applications), ("/Users/me/Applications/Better Mac.app", .applications),
        ("/Volumes/Better Mac/Better Mac.app", .diskImage),
        ("/private/var/folders/x/T/AppTranslocation/1/d/Better Mac.app", .diskImage),
        ("/Users/me/Downloads/Better Mac.app", .elsewhere), ("/Applications Old/Better Mac.app", .elsewhere),
    ])
    func knowsWhereItRuns(path: String, place: InstallPlace) {
        #expect(InstallPlace(appPath: path, home: "/Users/me") == place)
    }

    private func plan(_ place: InstallPlace, inPlace: Bool = false, configured: Bool = false, accessibility: Bool = false) -> SetupPlan {
        SetupPlan(place: place, runsInPlace: inPlace, wasConfigured: configured, hasAccessibility: accessibility)
    }

    @Test(arguments: [InstallPlace.diskImage, .elsewhere]) func anythingOutsideApplicationsOffersToInstall(place: InstallPlace) {
        let plan = plan(place, configured: true, accessibility: true)
        #expect(plan.offersInstall && !plan.configures && !plan.showsWindow)
    }

    @Test func theFirstLaunchConfiguresAndExplains() {
        let plan = plan(.applications, accessibility: true)
        #expect(!plan.offersInstall && plan.configures && plan.showsWindow)
    }

    @Test func laterLaunchesStayOutOfTheWay() {
        let plan = plan(.applications, configured: true, accessibility: true)
        #expect(!plan.offersInstall && !plan.configures && !plan.showsWindow)
    }

    @Test func aLostPermissionBringsTheWindowBack() {
        let plan = plan(.applications, configured: true)
        #expect(!plan.configures && plan.showsWindow)
    }

    @Test func aDevelopersCopyChangesNothing() {
        let plan = plan(.elsewhere, inPlace: true, accessibility: true)
        #expect(!plan.offersInstall && !plan.configures && !plan.showsWindow)
    }
}
