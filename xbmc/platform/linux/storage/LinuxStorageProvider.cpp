/*
 *  Copyright (C) 2005-2018 Team Kodi
 *  This file is part of Kodi - https://kodi.tv
 *
 *  SPDX-License-Identifier: GPL-2.0-or-later
 *  See LICENSES/README.md for more information.
 */

#include "LinuxStorageProvider.h"

#include "ServiceBroker.h"
#include "UDevProvider.h"
#include "resources/LocalizeStrings.h"
#include "resources/ResourcesComponent.h"
#ifdef HAS_DBUS
#include "UDisksProvider.h"
#include "UDisks2Provider.h"
#endif
#include "platform/posix/PosixMountProvider.h"

#ifdef TARGET_WEBOS
#include "application/ApplicationComponents.h"
#include "application/ApplicationPlayer.h"
#include "guilib/GUIComponent.h"
#include "guilib/GUIWindowManager.h"
#include "guilib/WindowIDs.h"
#include "messaging/ApplicationMessenger.h"
#include "settings/MediaSourceSettings.h"
#include "settings/Settings.h"
#include "settings/SettingsComponent.h"
#include "utils/URIUtils.h"
#include "video/VideoDatabase.h"
#include "video/VideoInfoScanner.h"
#include "video/VideoLibraryQueue.h"

#include <algorithm>
#include <fstream>
#include <sstream>
#include <string_view>

namespace
{
constexpr std::string_view USB_MOUNT_ROOT{"/tmp/usb/kodi-drives/"};

std::map<std::string, int> GetWebOSUsbMounts()
{
  std::map<std::string, int> mounts;
  std::ifstream mountInfo{"/proc/self/mountinfo"};
  std::string line;
  while (std::getline(mountInfo, line))
  {
    int id;
    std::string parent, device, root, path;
    std::istringstream fields{line};
    if (fields >> id >> parent >> device >> root >> path &&
        path.starts_with(USB_MOUNT_ROOT) && path.find('/', USB_MOUNT_ROOT.size()) == std::string::npos)
      mounts.insert_or_assign(std::move(path), id);
  }
  return mounts;
}

bool ScanWebOSUsbVideoSources(const std::string& mount)
{
  const auto settings = CServiceBroker::GetSettingsComponent()->GetSettings();
  if (!settings->GetBool(CSettings::SETTING_VIDEOLIBRARY_UPDATEONSTARTUP))
    return false;
  const auto* sources = CMediaSourceSettings::GetInstance().GetSources("video");
  if (!sources)
    return false;
  CVideoDatabase database;
  if (!database.Open())
    return false;

  bool queued = false;
  const auto prefix = mount + '/';
  const bool showProgress = !settings->GetBool(CSettings::SETTING_VIDEOLIBRARY_BACKGROUNDUPDATE);
  auto& library = CVideoLibraryQueue::GetInstance();
  for (const auto& source : *sources)
  {
    if (source.strPath != mount && !source.strPath.starts_with(prefix))
      continue;
    KODI::VIDEO::SScanSettings scanSettings;
    if (!database.GetScraperForPath(source.strPath, scanSettings) || scanSettings.noupdate ||
        scanSettings.exclude)
      continue;
    library.ScanLibrary(source.strPath, false, showProgress);
    queued = true;
  }
  return queued;
}
} // namespace
#endif

std::unique_ptr<IStorageProvider> IStorageProvider::CreateInstance()
{
  return std::make_unique<CLinuxStorageProvider>();
}

CLinuxStorageProvider::CLinuxStorageProvider()
{
  m_instance = NULL;

#ifdef HAS_DBUS
  if (CUDisks2Provider::HasUDisks2())
    m_instance = new CUDisks2Provider();
  else if (CUDisksProvider::HasUDisks())
    m_instance = new CUDisksProvider();
#endif
#ifdef HAVE_LIBUDEV
  if (m_instance == NULL)
    m_instance = new CUDevProvider();
#endif

  if (m_instance == NULL)
    m_instance = new CPosixMountProvider();
}

CLinuxStorageProvider::~CLinuxStorageProvider()
{
  delete m_instance;
}

void CLinuxStorageProvider::Initialize()
{
  m_instance->Initialize();
}

void CLinuxStorageProvider::Stop()
{
  m_instance->Stop();
}

void CLinuxStorageProvider::GetLocalDrives(std::vector<CMediaSource>& localDrives)
{
  // Home directory
  CMediaSource share;
  share.strPath = getenv("HOME");
  share.strName = CServiceBroker::GetResourcesComponent().GetLocalizeStrings().Get(21440);
  share.m_ignore = true;
  share.m_iDriveType = SourceType::LOCAL;
  localDrives.push_back(share);
  share.strPath = "/";
  share.strName = CServiceBroker::GetResourcesComponent().GetLocalizeStrings().Get(21453);
  localDrives.push_back(share);

  m_instance->GetLocalDrives(localDrives);
}

void CLinuxStorageProvider::GetRemovableDrives(std::vector<CMediaSource>& removableDrives)
{
  m_instance->GetRemovableDrives(removableDrives);
#ifdef TARGET_WEBOS
  for (const auto& mount : m_usbMounts)
  {
    const auto& path = mount.first;
    if (std::ranges::any_of(removableDrives, [&path](const auto& drive) {
          return URIUtils::PathEquals(drive.strPath, path);
        }))
      continue;

    CMediaSource share;
    share.strPath = path;
    share.strName = URIUtils::GetFileName(path);
    share.m_ignore = true;
    share.m_iDriveType = SourceType::REMOVABLE;
    removableDrives.push_back(std::move(share));
  }
#endif
}

bool CLinuxStorageProvider::Eject(const std::string& mountpath)
{
  return m_instance->Eject(mountpath);
}

std::vector<std::string> CLinuxStorageProvider::GetDiskUsage()
{
  return m_instance->GetDiskUsage();
}

bool CLinuxStorageProvider::PumpDriveChangeEvents(IStorageEventsCallback *callback)
{
  bool changed = m_instance->PumpDriveChangeEvents(callback);
#ifdef TARGET_WEBOS
  const auto now = std::chrono::steady_clock::now();
  if (now < m_nextUsbPoll)
    return changed;
  m_nextUsbPoll = now + std::chrono::seconds(2);

  auto mounts = GetWebOSUsbMounts();
  for (const auto& [path, id] : mounts)
  {
    const auto previous = m_usbMounts.find(path);
    if (previous == m_usbMounts.end() || previous->second != id)
      m_refreshHomeAfterUsbScan |= ScanWebOSUsbVideoSources(path);
  }
  changed |= mounts != m_usbMounts;
  m_usbMounts = std::move(mounts);

  if (m_refreshHomeAfterUsbScan && !CVideoLibraryQueue::GetInstance().IsScanningLibrary())
  {
    auto& windows = CServiceBroker::GetGUI()->GetWindowManager();
    if (windows.HasModalDialog(true))
      return changed;
    m_refreshHomeAfterUsbScan = false;
    const auto player = CServiceBroker::GetAppComponents().GetComponent<CApplicationPlayer>();
    if (windows.GetActiveWindow() == WINDOW_HOME && !player->IsPlaying())
      CServiceBroker::GetAppMessenger()->PostMsg(TMSG_GUI_ACTIVATE_WINDOW, WINDOW_HOME);
  }
#endif
  return changed;
}
