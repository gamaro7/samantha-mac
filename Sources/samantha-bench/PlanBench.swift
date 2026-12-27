import AppKit
import SamanthaBrain
import SamanthaCore

enum PlanBench {
    static func run(_ options: Options) async throws {
        let plan = Connections.plan
        if options.string("out", "") == "yes" {
            let isRevoked = try await plan.signOut()
            return print(isRevoked ? "Signed out" : "Signed out here, but ChatGPT didn't confirm it. Disconnect Samantha in ChatGPT's settings")
        }
        if !plan.isSignedIn {
            print("Finish signing in, in your browser")
            try await plan.signIn { address in await MainActor.run { _ = NSWorkspace.shared.open(address) } }
        }
        let models = try await plan.models()
        report("The plan lists its models", !models.isEmpty, models.map(\.slug).joined(separator: ", "))
        guard options.string("try", "") == "yes" else { return }
        for model in models {
            for effort in PlanRequest.efforts {
                for tools in PlanRequest.ToolPlace.allCases {
                    let brain = plan.brain(PlanRequest(quick: model.slug, thinking: model.slug, effort: effort, tools: tools))
                    try await CommandBench.run(brain, name: "\(model.slug), effort \(effort), tools \(tools.rawValue)", picture: nil, only: "screenshot: click")
                }
            }
        }
    }
}
