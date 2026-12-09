//
//  ADXVungleAdapter.m
//  ADXLibrary-LiftOff
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import "ADXVungleAdapter.h"

#import <ADXLibrary/ADXGdprManager.h>
#import <VungleAdsSDK/VungleAdsSDK.h>

NSString *const ADXVungleErrorDomain = @"com.adx.sdk.mediation.liftoff";

@implementation ADXVungleAdapter

+ (NSString *)adapterVersion {
    return [NSString stringWithFormat:@"%@.0", self.networkSdkVersion];
}

+ (NSString *)networkSdkVersion {
    return [VungleAds sdkVersion];
}

+ (void)initializeSdkWithConfiguration:(nullable NSDictionary *)configuration
                     completionHandler:(nullable ADXMediationAdapterCompletionHandler)completionHandler {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self initializeSdkWithConfiguration:configuration completionHandler:completionHandler];
        });
        return;
    }

    NSString *appId = configuration[@"app_id"];
    if (![appId isKindOfClass:NSString.class] || !appId.length) {
        NSError *error = [NSError errorWithDomain:ADXVungleErrorDomain
                                             code:ADXAdErrorSdkNotInitialize
                                      description:@"Liftoff requires app_id."];
        if (completionHandler) {
            completionHandler(NO, error);
        }
        return;
    }

    // Both fullscreen formats share SDK initialization on the main thread.
    static NSString *sdkAppId;
    static NSMutableArray<ADXMediationAdapterCompletionHandler> *pendingHandlers;
    if (sdkAppId && ![sdkAppId isEqualToString:appId]) {
        NSError *error = [NSError errorWithDomain:ADXVungleErrorDomain
                                             code:ADXAdErrorSdkNotInitialize
                                      description:@"Liftoff SDK already uses a different app ID."];
        if (completionHandler) {
            completionHandler(NO, error);
        }
        return;
    }
    if (pendingHandlers) {
        if (completionHandler) {
            [pendingHandlers addObject:[completionHandler copy]];
        }
        return;
    }
    if ([VungleAds isInitialized]) {
        if (completionHandler) {
            completionHandler(YES, nil);
        }
        return;
    }

    sdkAppId = [appId copy];
    pendingHandlers = [NSMutableArray array];
    if (completionHandler) {
        [pendingHandlers addObject:[completionHandler copy]];
    }

    ADXConsentState consentState = [ADXGdprManager sharedInstance].consentState;
    if (consentState == ADXConsentStateConfirm || consentState == ADXConsentStateDenied) {
        [VunglePrivacySettings setGDPRStatus:consentState == ADXConsentStateConfirm];
    }

    [VungleAds initWithAppId:appId completion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                sdkAppId = nil;
            } else {
                ADXLogInfo(@"Liftoff SDK (v%@) initialized successfully.", self.networkSdkVersion);
            }

            NSArray<ADXMediationAdapterCompletionHandler> *handlers = pendingHandlers;
            pendingHandlers = nil;
            for (ADXMediationAdapterCompletionHandler handler in handlers) {
                handler(error == nil, error);
            }
        });
    }];
}

@end
