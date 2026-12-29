// SPDX-License-Identifier: GPL-3.0-only
#include <windows.h>
#include <commctrl.h>
#include <networkisolation.h>
#include <sddl.h>
#include <shlwapi.h>

#include <algorithm>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "resource.h"

#pragma comment(linker, "/manifestdependency:\"type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")

namespace {
using Config = std::map<std::wstring, DWORD>;

struct App {
  std::wstring sid;
  std::wstring title;
  std::wstring identity;
  bool checked;
};

struct State {
  Config original;
  std::vector<App> apps;
  std::vector<size_t> visible;
};

std::wstring SidText(PSID sid) {
  LPWSTR value = nullptr;
  if (!sid || !IsValidSid(sid) || !ConvertSidToStringSidW(sid, &value)) return {};
  std::wstring text(value);
  LocalFree(value);
  return text;
}

DWORD ReadConfig(Config& result) {
  DWORD count = 0;
  PSID_AND_ATTRIBUTES entries = nullptr;
  DWORD error = NetworkIsolationGetAppContainerConfig(&count, &entries);
  if (error != ERROR_SUCCESS) return error;
  // Each SID and the containing array are separate process heap allocations.
  for (DWORD i = 0; i < count; ++i) {
    const auto sid = SidText(entries[i].Sid);
    if (sid.empty() || !result.emplace(sid, entries[i].Attributes).second) {
      error = ERROR_INVALID_DATA;
    }
    if (entries[i].Sid) HeapFree(GetProcessHeap(), 0, entries[i].Sid);
  }
  if (entries) HeapFree(GetProcessHeap(), 0, entries);
  return error;
}

DWORD Load(State& state) {
  State next;
  DWORD error = ReadConfig(next.original);
  if (error != ERROR_SUCCESS) return error;
  DWORD count = 0;
  PINET_FIREWALL_APP_CONTAINER containers = nullptr;
  error = NetworkIsolationEnumAppContainers(0, &count, &containers);
  if (error != ERROR_SUCCESS) return error;
  std::map<std::wstring, App> apps;
  for (DWORD i = 0; i < count; ++i) {
    const auto& container = containers[i];
    const auto sid = SidText(container.appContainerSid);
    if (sid.empty()) continue;
    const std::wstring name = container.appContainerName ? container.appContainerName : L"";
    const std::wstring title = container.displayName ? container.displayName : L"";
    apps.emplace(sid, App{sid, title.empty() ? name : title,
                          name.empty() ? sid : name, next.original.count(sid) != 0});
  }
  if (containers) NetworkIsolationFreeAppContainers(containers);
  // An exemption can outlive its installed app. Keep it unless explicitly unchecked.
  for (const auto& [sid, attributes] : next.original) {
    apps.emplace(sid, App{sid, L"未识别的应用", sid, true});
  }
  for (auto& entry : apps) next.apps.push_back(std::move(entry.second));
  std::sort(next.apps.begin(), next.apps.end(), [](const App& a, const App& b) {
    if (a.checked != b.checked) return a.checked;
    return a.title < b.title;
  });
  state = std::move(next);
  return ERROR_SUCCESS;
}

Config Selection(const State& state) {
  Config result;
  for (const auto& app : state.apps) {
    if (!app.checked) continue;
    const auto it = state.original.find(app.sid);
    result.emplace(app.sid, it == state.original.end() ? 0 : it->second);
  }
  return result;
}

DWORD WriteConfig(const Config& desired) {
  std::vector<std::unique_ptr<void, decltype(&LocalFree)>> owned;
  std::vector<SID_AND_ATTRIBUTES> entries;
  for (const auto& [text, attributes] : desired) {
    PSID sid = nullptr;
    if (!ConvertStringSidToSidW(text.c_str(), &sid)) return GetLastError();
    owned.emplace_back(sid, LocalFree);
    entries.push_back({sid, attributes});
  }
  // The API takes a non-null array even when clearing the final entry.
  SID_AND_ATTRIBUTES empty{};
  return NetworkIsolationSetAppContainerConfig(static_cast<DWORD>(entries.size()),
                                              entries.empty() ? &empty : entries.data());
}

DWORD Save(const State& state, const Config& desired) {
  Config current;
  DWORD error = ReadConfig(current);
  if (error != ERROR_SUCCESS) return error;
  if (current != state.original) return ERROR_REVISION_MISMATCH;
  error = WriteConfig(desired);
  if (error != ERROR_SUCCESS) return error;
  Config updated;
  error = ReadConfig(updated);
  if (error != ERROR_SUCCESS) return error;
  if (updated != desired) return ERROR_REVISION_MISMATCH;
  return ERROR_SUCCESS;
}

void Report(HWND dialog, DWORD error) {
  std::wstring message = L"无法完成操作。请刷新后重试。";
  if (error == ERROR_REVISION_MISMATCH) {
    message = L"系统回环豁免列表已变化，请刷新并重新确认要修改的应用。";
  } else if (error == ERROR_ACCESS_DENIED) {
    message = L"需要管理员权限，请从华润赢重新打开回环豁免工具。";
  }
  message += L"\nWindows 错误码：" + std::to_wstring(error);
  MessageBoxW(dialog, message.c_str(), L"华润赢 · 回环豁免", MB_ICONWARNING);
}

void Capture(HWND list, State& state) {
  for (size_t i = 0; i < state.visible.size(); ++i) {
    state.apps[state.visible[i]].checked = ListView_GetCheckState(list, static_cast<int>(i)) != 0;
  }
}

void Populate(HWND dialog, State& state) {
  HWND list = GetDlgItem(dialog, IDC_APPS);
  wchar_t filter[256]{};
  GetDlgItemTextW(dialog, IDC_SEARCH, filter, ARRAYSIZE(filter));
  SendMessageW(list, WM_SETREDRAW, FALSE, 0);
  ListView_DeleteAllItems(list);
  state.visible.clear();
  for (size_t i = 0; i < state.apps.size(); ++i) {
    auto& app = state.apps[i];
    if (*filter && !StrStrIW(app.title.c_str(), filter) &&
        !StrStrIW(app.identity.c_str(), filter) && !StrStrIW(app.sid.c_str(), filter)) continue;
    LVITEMW item{};
    item.mask = LVIF_TEXT;
    item.iItem = static_cast<int>(state.visible.size());
    item.pszText = app.title.data();
    const int row = ListView_InsertItem(list, &item);
    if (row < 0) continue;
    state.visible.push_back(i);
    ListView_SetItemText(list, row, 1, app.identity.data());
    ListView_SetCheckState(list, row, app.checked);
  }
  SendMessageW(list, WM_SETREDRAW, TRUE, 0);
  InvalidateRect(list, nullptr, TRUE);
}

INT_PTR CALLBACK DialogProc(HWND dialog, UINT message, WPARAM param, LPARAM data) {
  if (message == WM_INITDIALOG) {
    SetWindowLongPtrW(dialog, DWLP_USER, data);
    const auto icon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP));
    SendMessageW(dialog, WM_SETICON, ICON_SMALL, reinterpret_cast<LPARAM>(icon));
    HWND list = GetDlgItem(dialog, IDC_APPS);
    ListView_SetExtendedListViewStyle(list, LVS_EX_CHECKBOXES | LVS_EX_FULLROWSELECT |
                                               LVS_EX_DOUBLEBUFFER | LVS_EX_LABELTIP);
    RECT rect{};
    GetClientRect(list, &rect);
    LVCOLUMNW column{};
    column.mask = LVCF_TEXT | LVCF_WIDTH;
    column.cx = (rect.right - GetSystemMetrics(SM_CXVSCROLL)) / 2;
    wchar_t title[] = L"应用";
    wchar_t identity[] = L"应用容器";
    column.pszText = title;
    ListView_InsertColumn(list, 0, &column);
    column.pszText = identity;
    ListView_InsertColumn(list, 1, &column);
    SendDlgItemMessageW(dialog, IDC_SEARCH, EM_SETLIMITTEXT, 255, 0);
    Populate(dialog, *reinterpret_cast<State*>(data));
    return TRUE;
  }
  if (message != WM_COMMAND) return FALSE;
  auto* state = reinterpret_cast<State*>(GetWindowLongPtrW(dialog, DWLP_USER));
  if (!state) return FALSE;
  HWND list = GetDlgItem(dialog, IDC_APPS);
  switch (LOWORD(param)) {
    case IDC_SEARCH:
      if (HIWORD(param) != EN_CHANGE) return FALSE;
      Capture(list, *state);
      Populate(dialog, *state);
      return TRUE;
    case IDC_SELECT:
    case IDC_CLEAR:
      ListView_SetCheckState(list, -1, LOWORD(param) == IDC_SELECT);
      return TRUE;
    case IDC_RELOAD: {
      Capture(list, *state);
      if (Selection(*state) != state->original &&
          MessageBoxW(dialog, L"刷新会丢弃未保存的更改，是否继续？", L"华润赢",
                      MB_OKCANCEL | MB_DEFBUTTON2) != IDOK) return TRUE;
      const auto error = Load(*state);
      if (error) Report(dialog, error);
      else Populate(dialog, *state);
      return TRUE;
    }
    case IDOK: {
      Capture(list, *state);
      const auto desired = Selection(*state);
      if (desired != state->original) {
        if (MessageBoxW(dialog, L"确认将当前选择保存到 Windows 回环豁免列表？",
                        L"华润赢 · 回环豁免", MB_OKCANCEL | MB_DEFBUTTON2 |
                        MB_ICONQUESTION) != IDOK) return TRUE;
        const auto error = Save(*state, desired);
        if (error) {
          Report(dialog, error);
          return TRUE;
        }
      }
      EndDialog(dialog, IDOK);
      return TRUE;
    }
    case IDCANCEL:
      EndDialog(dialog, IDCANCEL);
      return TRUE;
  }
  return FALSE;
}
}  // namespace

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR args, int) {
  State state;
  const DWORD error = Load(state);
  // The package smoke test never opens a dialog or requests a settings change.
  if (wcscmp(args, L"--check") == 0) {
    if (error) return static_cast<int>(error);
    return Selection(state) == state.original ? 0 : ERROR_INVALID_DATA;
  }
  if (error) {
    Report(nullptr, error);
    return 1;
  }
  INITCOMMONCONTROLSEX controls{sizeof(controls), ICC_LISTVIEW_CLASSES};
  if (!InitCommonControlsEx(&controls)) return 1;
  return DialogBoxParamW(instance, MAKEINTRESOURCEW(IDD_LOOPBACK), nullptr, DialogProc,
                         reinterpret_cast<LPARAM>(&state)) == -1 ? 1 : 0;
}
