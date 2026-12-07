#!/usr/bin/env python3
"""A stand-in for an old Supermicro BMC (Redfish 1.0.x with the OEM ISO mount), for tests/run.sh.
Usage: fake-bmc.py <port> <calls.log> [unlicensed]"""
import base64, json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

USER, PASSWORD = "ADMIN", 's3cret"x'
log = open(sys.argv[2], "a", buffering=1)
licensed = len(sys.argv) < 4
state = {"power": "Off", "host": "", "path": "", "mounted": False, "boot": {"BootSourceOverrideEnabled": "Disabled", "BootSourceOverrideTarget": "None"}}
TARGETS = ["None", "Pxe", "Hdd", "CD/DVD", "UsbCd", "UefiCd", "UefiUsbCd"]


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, data=None, code=200):
        body = json.dumps(data if data is not None else {"Success": {"code": "Base.v1_4_0.Success"}}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def error(self, code, message):
        self.reply({"error": {"code": "Base.v1_4_0.GeneralError", "@Message.ExtendedInfo": [{"Message": message}]}}, code)

    def handle_any(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(n) or b"{}") if n else {}
        want = "Basic " + base64.b64encode(("%s:%s" % (USER, PASSWORD)).encode()).decode()
        if self.headers.get("Authorization") != want:
            return self.reply({"error": {"code": "Base.v1_4_0.GeneralError"}}, 401)
        shown = dict(body, Password="<hidden>") if "Password" in body else body
        log.write("%s %s %s\n" % (self.command, self.path, json.dumps(shown, sort_keys=True)))
        p, m = self.path, self.command
        if p == "/redfish/v1/Systems/1" and m == "GET":
            return self.reply({"PowerState": state["power"], "Boot": state["boot"]})
        if p == "/redfish/v1/Systems/1" and m == "PATCH":
            boot = body.get("Boot", {})
            if boot.get("BootSourceOverrideTarget") not in TARGETS:
                return self.error(400, "The value for the property BootSourceOverrideTarget is not in the list of acceptable values")
            state["boot"] = boot
            return self.reply()
        if p == "/redfish/v1/Systems/1/Actions/ComputerSystem.Reset":
            t = body.get("ResetType")
            if t == "ForceRestart" and state["power"] == "Off":
                return self.error(400, "The system is powered off")
            if t in ("On", "ForceRestart"):
                state["power"] = "On"
            elif t == "ForceOff":
                state["power"] = "Off"
            elif t != "GracefulShutdown":
                return self.error(400, "unsupported ResetType")
            return self.reply()
        if p == "/redfish/v1/Managers/1/VM1":
            members = [{"@odata.id": "/redfish/v1/Managers/1/VM1/CD1"}] if state["mounted"] else []
            return self.reply({"Members@odata.count": len(members), "Members": members or None})
        if p == "/redfish/v1/Managers/1/VM1/CD1" and state["mounted"]:
            return self.reply({"Image": state["host"] + state["path"], "ImageName": state["path"].rsplit("/", 1)[-1], "Inserted": True})
        if p.startswith("/redfish/v1/Managers/1/VM1/CfgCD"):
            if not licensed:
                return self.error(400, "Not licensed to perform this request. The following licenses DCMS  were needed")
            if m == "PATCH":
                if not body.get("Host") or not body.get("Path"):
                    return self.error(400, "empty value")
                state["host"], state["path"] = body["Host"], body["Path"]
                return self.reply()
            if p.endswith("IsoConfig.Mount"):
                state["mounted"] = True
                return self.reply()
            if p.endswith("IsoConfig.UnMount"):
                state["mounted"] = False
                return self.reply()
        self.reply({"error": {"code": "Base.v1_4_0.GeneralError"}}, 404)

    do_GET = do_POST = do_PATCH = handle_any


HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
