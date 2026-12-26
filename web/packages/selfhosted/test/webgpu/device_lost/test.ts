import {
    injectRuffleAndWait,
    openTest,
    playAndMonitor,
    throwIfError,
} from "../../utils.js";
import { expect } from "chai";

declare global {
    interface Window {
        gpuDevice?: { destroy(): void; lost: Promise<unknown> };
    }
}

async function expectDeviceLostMessage() {
    const player = await browser.$("#objectElement").getElement();

    const message = await player.shadow$("#message-overlay");
    await message.waitForDisplayed({ timeout: 10000 });
    expect(await message.getText()).to.include(
        "lost access to the graphics card",
    );

    expect(await player.shadow$("#panic").isExisting()).to.equal(false);
    await throwIfError(browser);
}

describe("WebGPU: Device lost", () => {
    it("load the test", async () => {
        await openTest(browser, "webgpu/device_lost");
        await injectRuffleAndWait(browser);
        const player = await browser.$("<ruffle-object>").getElement();
        await playAndMonitor(browser, player, ["Loaded test!"]);
    });

    it("keeps the device while playing", async () => {
        // A browser with wrong flags may lose the device on its own.
        const state = await browser.execute(async () => {
            if (!window.gpuDevice) {
                return "no device";
            }

            return await Promise.race([
                window.gpuDevice.lost.then(() => "lost"),
                new Promise((resolve) =>
                    setTimeout(() => resolve("playing"), 1000),
                ),
            ]);
        });

        expect(state).to.equal("playing");
        await throwIfError(browser);
    });

    it("shows a message once the device is lost", async () => {
        await browser.execute(() => window.gpuDevice!.destroy());
        await expectDeviceLostMessage();
    });

    it("shows a message if the device is lost before it's used", async () => {
        await openTest(
            browser,
            "webgpu/device_lost",
            "index.html?loseBeforeUse",
        );
        await injectRuffleAndWait(browser);
        await expectDeviceLostMessage();
    });
});
