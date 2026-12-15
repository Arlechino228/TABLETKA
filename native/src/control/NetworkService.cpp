#include "NativePanel.h"
#include <windows.h>
#include <QSet>
#include <wlanapi.h>
#include <QXmlStreamWriter>
#include <QRegularExpression>
#include <atomic>

namespace {
template<class T> struct WlanBuffer {
    T *p=nullptr;
    ~WlanBuffer(){if(p) WlanFreeMemory(p);}
    T *operator->() const {return p;}
    void **out(){return reinterpret_cast<void**>(&p);}
};
QString failure(DWORD code){
    if(code==ERROR_ACCESS_DENIED)return "Access denied. Allow location for desktop apps or check WLAN policy.";
    if(code==ERROR_SERVICE_NOT_ACTIVE)return "Windows WLAN AutoConfig is stopped.";
    if(code==ERROR_INVALID_STATE)return "Turn on Wi-Fi to continue.";
    return QString("Wi-Fi operation failed (Windows %1)").arg(code);
}
QByteArray raw(const DOT11_SSID &s){
    return QByteArray(reinterpret_cast<const char*>(s.ucSSID),int(std::min<ULONG>(s.uSSIDLength,32)));
}
QString security(DOT11_AUTH_ALGORITHM auth){
    switch(auth){
        case DOT11_AUTH_ALGO_80211_OPEN:return "Open";
        case DOT11_AUTH_ALGO_WPA_PSK:return "WPA-PSK";
        case DOT11_AUTH_ALGO_RSNA_PSK:return "WPA2-Personal";
        case DOT11_AUTH_ALGO_RSNA:return "WPA2-Enterprise";
        case DOT11_AUTH_ALGO_WPA3_SAE:return "WPA3-Personal";
        case DOT11_AUTH_ALGO_OWE:return "Enhanced open";
        default:return "Secured";
    }
}
QString makeProfile(QByteArray ssid,QString name,QString password,bool sae){
    QString xml;
    QXmlStreamWriter w(&xml);
    w.writeStartElement("WLANProfile");
    w.writeDefaultNamespace("http://www.microsoft.com/networking/WLAN/profile/v1");
    w.writeTextElement("name",name);
    w.writeStartElement("SSIDConfig");w.writeStartElement("SSID");
    w.writeTextElement("hex",QString::fromLatin1(ssid.toHex()));
    w.writeEndElement();w.writeEndElement();
    w.writeTextElement("connectionType","ESS");w.writeTextElement("connectionMode","manual");
    w.writeStartElement("MSM");w.writeStartElement("security");w.writeStartElement("authEncryption");
    w.writeTextElement("authentication",sae?"WPA3SAE":"WPA2PSK");
    w.writeTextElement("encryption","AES");w.writeTextElement("useOneX","false");
    w.writeEndElement();
    w.writeStartElement("sharedKey");
    w.writeTextElement("keyType",password.size()==64?"networkKey":"passPhrase");
    w.writeTextElement("protected","false");
    w.writeTextElement("keyMaterial",password);
    w.writeEndDocument();
    return xml;
}
class NetworkService final:public Backend {
    HANDLE handle=nullptr;
    GUID id{};
    std::atomic_bool scanning=false,connecting=false,failed=false;
    QHash<QString,WLAN_AVAILABLE_NETWORK> known;
    static void WINAPI notify(PWLAN_NOTIFICATION_DATA n,void *context){
        auto &self=*static_cast<NetworkService*>(context);
        if(!n)return;
        if(n->NotificationSource==WLAN_NOTIFICATION_SOURCE_ACM){
            switch(n->NotificationCode){
            case wlan_notification_acm_scan_complete:self.scanning=false;break;
            case wlan_notification_acm_scan_fail:self.scanning=false;self.failed=true;break;
            case wlan_notification_acm_connection_attempt_fail:self.connecting=false;self.failed=true;break;
            case wlan_notification_acm_connection_complete:
                self.connecting=false;
                if(n->pData && n->dwDataSize>=sizeof(WLAN_CONNECTION_NOTIFICATION_DATA))
                    self.failed=static_cast<WLAN_CONNECTION_NOTIFICATION_DATA*>(n->pData)->wlanReasonCode!=0;
                break;
            case wlan_notification_acm_disconnected:self.connecting=false;break;
            default:break;
            }
        }
        self.changed();
    }
    void close(){
        if(handle){
            WlanRegisterNotification(handle,0,TRUE,nullptr,nullptr,nullptr,nullptr);
            WlanCloseHandle(handle,nullptr);handle=nullptr;
        }
        scanning=false;connecting=false;failed=false;known.clear();
    }
    QString join(QVariantMap &args){
        const auto key=args.value("key").toString();
        if(!known.contains(key))return "Network no longer available. Scan again.";
        auto item=known.value(key);
        QString profile=QString::fromWCharArray(item.strProfileName);
        WLAN_CONNECTION_PARAMETERS p{};
        p.dot11BssType=dot11_BSS_type_infrastructure;
        if(profile.isEmpty() && !item.bSecurityEnabled){
            p.wlanConnectionMode=wlan_connection_mode_discovery_unsecure;
            p.pDot11Ssid=&item.dot11Ssid;
        }else{
            if(profile.isEmpty()){
                auto auth=item.dot11DefaultAuthAlgorithm;
                bool sae=auth==DOT11_AUTH_ALGO_WPA3_SAE;
                if((!sae && auth!=DOT11_AUTH_ALGO_RSNA_PSK) || item.dot11DefaultCipherAlgorithm!=DOT11_CIPHER_ALGO_CCMP)
                    return "Use Windows for this authentication type.";
                auto password=args.take("password").toString();
                bool hex=!sae && QRegularExpression("^[0-9a-fA-F]{64}$").match(password).hasMatch();
                if(!hex && (password.size()<8 || password.size()>63))return "Enter a valid Wi-Fi passphrase (8 to 63 characters).";
                auto ssid=raw(item.dot11Ssid);
                profile=QString::fromUtf8(ssid);
                if(profile.isEmpty() || profile.contains(QChar(0)))return "Use Windows for this SSID.";
                auto xml=makeProfile(ssid,profile,password,sae);
                DWORD reason=0;
                // The Windows per-user profile store owns the credential. Never overwrite another profile.
                DWORD rc=WlanSetProfile(handle,&id,WLAN_PROFILE_USER,reinterpret_cast<LPCWSTR>(xml.utf16()),nullptr,FALSE,nullptr,&reason);
                SecureZeroMemory(xml.data(),xml.size()*sizeof(QChar));
                password.fill(QChar(0));
                if(rc!=ERROR_SUCCESS)return failure(rc);
            }
            p.wlanConnectionMode=wlan_connection_mode_profile;
            p.strProfile=reinterpret_cast<LPCWSTR>(profile.utf16());
        }
        connecting=true;
        auto rc=WlanConnect(handle,&id,&p,nullptr);
        if(rc){connecting=false;return failure(rc);}
        return {};
    }
public:
    ~NetworkService(){close();}
    QVariantMap run(bool active,bool details,QString command,QVariantMap args) override {
        if(!active){close();return {};}
        QVariantMap out;
        auto error=[&](DWORD rc){
            out["error"]=failure(rc);
            if(rc==ERROR_ACCESS_DENIED)out["denied"]=true;
            return out;
        };
        DWORD rc=0,size=0;
        if(!handle){
            DWORD negotiated=0;
            rc=WlanOpenHandle(2,nullptr,&negotiated,&handle);
            if(rc)return error(rc);
            rc=WlanRegisterNotification(handle,WLAN_NOTIFICATION_SOURCE_ACM|WLAN_NOTIFICATION_SOURCE_MSM,TRUE,notify,this,nullptr,nullptr);
            if(rc)WlanRegisterNotification(handle,WLAN_NOTIFICATION_SOURCE_ACM,TRUE,notify,this,nullptr,nullptr);
        }
        WlanBuffer<WLAN_INTERFACE_INFO_LIST> list;
        rc=WlanEnumInterfaces(handle,nullptr,&list.p);
        if(rc)return error(rc);
        if(!list->dwNumberOfItems)return {{"adapter",false},{"error","No Wi-Fi adapter found."}};
        auto pick=&list->InterfaceInfo[0];
        for(DWORD i=0;i<list->dwNumberOfItems;++i)
            if(list->InterfaceInfo[i].isState==wlan_interface_state_connected)pick=&list->InterfaceInfo[i];
        if(!IsEqualGUID(id,pick->InterfaceGuid))known.clear();
        id=pick->InterfaceGuid;
        out["adapter"]=true;
        out["device"]=QString::fromWCharArray(pick->strInterfaceDescription);
        WlanBuffer<WLAN_RADIO_STATE> state;
        rc=WlanQueryInterface(handle,&id,wlan_intf_opcode_radio_state,nullptr,&size,state.out(),nullptr);
        bool on=false,hardware=false;
        if(!rc){
            for(DWORD i=0;i<state->dwNumberOfPhys;++i){
                auto phy=state->PhyRadioState[i];
                if(phy.dot11HardwareRadioState!=dot11_radio_state_on)continue;
                hardware=true;
                if(command=="toggleWifi"){
                    phy.dot11SoftwareRadioState=args["on"].toBool()?dot11_radio_state_on:dot11_radio_state_off;
                    auto set=WlanSetInterface(handle,&id,wlan_intf_opcode_radio_state,sizeof(phy),&phy,nullptr);
                    if(set){out["error"]=failure(set);break;}
                }
                on|=phy.dot11SoftwareRadioState==dot11_radio_state_on;
            }
        }else if(pick->isState==wlan_interface_state_connected)on=true;
        out["toggle"]=hardware;
        out["on"]=on;
        if(!on && !hardware)return error(rc?rc:ERROR_INVALID_STATE);
        if(!on){known.clear();scanning=false;connecting=false;return out;}
        if(command=="finish"){
            if(connecting || scanning)out["error"]="Operation timed out. Refresh to check the current state.";
            connecting=false;scanning=false;
        }
        if(command=="disconnect"){
            rc=WlanDisconnect(handle,&id,nullptr);
            if(rc)return error(rc);
        }else if(command=="join"){
            auto why=join(args);if(!why.isEmpty())out["error"]=why;
        }
        out["connected"]=pick->isState==wlan_interface_state_connected;
        if(pick->isState==wlan_interface_state_connected){
            WlanBuffer<WLAN_CONNECTION_ATTRIBUTES> link;
            rc=WlanQueryInterface(handle,&id,wlan_intf_opcode_current_connection,nullptr,&size,link.out(),nullptr);
            if(rc)error(rc);
            else{
                auto &a=link->wlanAssociationAttributes;
                out["name"]=QString::fromUtf8(raw(a.dot11Ssid));out["signal"]=int(a.wlanSignalQuality);
                out["security"]=security(link->wlanSecurityAttributes.dot11AuthAlgorithm);
            }
        }
        if(details && command=="scan" && !scanning){
            scanning=true;
            rc=WlanScan(handle,&id,nullptr,nullptr,nullptr);
            out["scanCode"]=uint(rc);
            if(rc){scanning=false;error(rc);}
        }
        if(!details)scanning=false;
        out["scanning"]=scanning.load();out["connecting"]=connecting.load();
        if(details){
            WlanBuffer<WLAN_PROFILE_INFO_LIST> profiles;
            QSet<QString> saved;
            if(!WlanGetProfileList(handle,&id,nullptr,&profiles.p))
                for(DWORD i=0;i<profiles->dwNumberOfItems;++i)saved.insert(QString::fromWCharArray(profiles->ProfileInfo[i].strProfileName));
            out["profiles"]=saved.size();
            WlanBuffer<WLAN_AVAILABLE_NETWORK_LIST> nets;
            rc=WlanGetAvailableNetworkList(handle,&id,0,nullptr,&nets.p);
            known.clear();
            QVariantList rows;
            // Windows can allow profile management but deny discovery. Profile
            // names are not SSIDs and give no evidence of signal or proximity.
            if(rc)error(rc);
            if(!rc){
                for(DWORD i=0;i<nets->dwNumberOfItems;++i){
                    auto &n=nets->Network[i];
                    auto ssid=raw(n.dot11Ssid);
                    if(ssid.isEmpty() || n.dot11BssType!=dot11_BSS_type_infrastructure)continue;
                    auto auth=n.dot11DefaultAuthAlgorithm;
                    auto profile=QString::fromWCharArray(n.strProfileName);
                    saved.remove(profile);
                    auto key=QString::fromLatin1(ssid.toHex())+"-"+QString::number(auth)+"-"+profile;
                    if(known.contains(key))continue;
                    known.insert(key,n);
                    const bool personal=(auth==DOT11_AUTH_ALGO_RSNA_PSK || auth==DOT11_AUTH_ALGO_WPA3_SAE) && n.dot11DefaultCipherAlgorithm==DOT11_CIPHER_ALGO_CCMP;
                    QVariantMap row{{"key",key},{"name",QString::fromUtf8(ssid)},{"signal",int(n.wlanSignalQuality)},
                        {"secure",bool(n.bSecurityEnabled)},{"security",n.bSecurityEnabled && auth==DOT11_AUTH_ALGO_80211_OPEN?"WEP":security(auth)},
                        {"saved",!profile.isEmpty() || bool(n.dwFlags&WLAN_AVAILABLE_NETWORK_HAS_PROFILE)},
                        {"connected",bool(n.dwFlags&WLAN_AVAILABLE_NETWORK_CONNECTED)},
                        {"supported",bool(n.bNetworkConnectable && (personal || !profile.isEmpty() || !n.bSecurityEnabled))}};
                    if(row["connected"].toBool())rows.prepend(row);else rows.append(row);
                }
            }
            auto remaining=saved.values();
            remaining.sort(Qt::CaseInsensitive);
            for(const auto &profile:remaining){
                if(profile.isEmpty() || profile.size()>=WLAN_MAX_NAME_LENGTH)continue;
                WLAN_AVAILABLE_NETWORK record{};
                profile.toWCharArray(record.strProfileName);
                QString key="profile:"+profile;
                known.insert(key,record);
                rows.append(QVariantMap{{"key",key},{"name",profile},{"profileOnly",true},
                    {"saved",true},{"supported",true},{"connected",false}});
            }
            out["rows"]=rows;
        }
        out["scanning"]=scanning.load();out["connecting"]=connecting.load();
        if(failed.exchange(false))out["error"]="Windows could not complete the Wi-Fi operation. Check network and credentials.";
        return out;
    }
};
}
Backend *networkBackend(){return new NetworkService;}
